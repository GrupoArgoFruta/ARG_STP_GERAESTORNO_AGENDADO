-- ============================================================================
-- Consulta de acompanhamento: status da provisão de um Pedido de Compra
-- (TIPMOV = 'O') após o fluxo dos botões ARG_STP_MARCARPROV / ARG_STP_DESMARCARPROV.
--
-- Contexto: o botão só grava a flag AD_PROVISIONA em TGFCAB. Quem efetivamente
-- gera os lançamentos contábeis é o mecanismo NATIVO de contabilização do
-- Sankhya (agendador), disparado pela fórmula em TGFCTB que referencia
-- CAB.AD_PROVISIONA (mesma fórmula usada no WHERE do ARG_STP_MARCARPROV).
-- Cada lançamento gerado pelo agendador fica rastreado em TCBINT
-- (ORIGEM='E', NUNICO=NUNOTA do pedido) - é exatamente essa tabela que o
-- ARG_STP_DESMARCARPROV já consulta para bloquear a desmarcação de pedido
-- contabilizado.
--
-- Esta consulta junta TGFCAB -> TCBINT -> TCBLAN para mostrar, por pedido:
--   - se a PROVISÃO (1ª perna, INDESTORNADO IN ('N','F')) já foi lançada;
--   - se o ESTORNO (2ª perna, INDESTORNADO = 'S') já foi lançado.
--
-- ATENÇÃO: a junção TCBINT -> TCBLAN por CODEMP+REFERENCIA+NUMLOTE+NUMLANC é
-- a chave natural da TCBLAN (mesma usada no ARG_STP_GERAESTORNO_AGENDADO),
-- mas ainda NÃO foi validada com dados reais de um pedido já processado pelo
-- agendador nativo - rodar contra o pedido 812851 em Treinamento (depois que
-- o agendador tiver processado a marcação) para confirmar que retorna as
-- linhas esperadas antes de usar isso em qualquer tela/dashboard.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1) DETALHE: uma linha por lançamento vinculado ao pedido
-- ---------------------------------------------------------------------------
SELECT
    CAB.NUNOTA,
    CAB.NUMNOTA,
    CAB.DTNEG,
    PAR.NOMEPARC,
    CAB.AD_PROVISIONA,
    LAN.NUMLANC,
    LAN.NUMLOTE,
    LAN.REFERENCIA          AS DT_LANCAMENTO,
    LAN.TIPLANC,             -- D=Débito / R=Crédito
    LAN.VLRLANC,
    LAN.CODCTACTB,
    LAN.CODCENCUS,
    LAN.INDESTORNADO,        -- N=não é estorno / F=foi estornado / S=é o estorno / A=estorno já estornado
    LAN.COMPLHIST
FROM TGFCAB CAB
JOIN TGFPAR PAR
  ON PAR.CODPARC = CAB.CODPARC
LEFT JOIN TCBINT TCI
  ON TCI.ORIGEM = 'E'
 AND TCI.NUNICO = CAB.NUNOTA
LEFT JOIN TCBLAN LAN
  ON LAN.CODEMP     = TCI.CODEMP
 AND LAN.REFERENCIA = TCI.REFERENCIA
 AND LAN.NUMLOTE    = TCI.NUMLOTE
 AND LAN.NUMLANC    = TCI.NUMLANC
WHERE CAB.TIPMOV = 'O'
  AND CAB.NUNOTA = 812851   -- << trocar pelo pedido de teste
ORDER BY LAN.REFERENCIA, LAN.SEQUENCIA;


-- ---------------------------------------------------------------------------
-- 2) RESUMO: versão usada pelo gadget "STATUS DA PROVISÃO DE UM PEDIDO DE
--    COMPRA" (Construtor de Componentes) - uma linha por pedido, com
--    parâmetro de período (:P_PERIODO.INI/FIN por DTNEG) e a coluna FATURADO.
--
-- CORREÇÃO (18/08/2026): a coluna FATURADO usava só CAB.PENDENTE ('N' =
-- Faturado) - a MESMA falha de fundo que causou o bug do estorno em pedido
-- parcial (ver CORREÇÃO 5 em ARG_STP_GERAESTORNO_AGENDADO.sql). Um pedido
-- recebido PARCIALMENTE tem PENDENTE='S' mesmo já tendo nota fiscal de
-- entrada (TIPMOV='C') vinculada - o dashboard mostrava "Não Faturado" pra
-- um pedido que já tinha nota, só porque ainda sobrava saldo em aberto.
-- Trocado pra checar a MESMA condição EXISTS usada no gatilho do estorno -
-- FATURADO agora significa "existe nota de destino TIPMOV='C' vinculada",
-- não o status de saldo do pedido. Como o CASE não referencia mais
-- CAB.PENDENTE, ele saiu do GROUP BY (não precisa mais estar lá).
-- ---------------------------------------------------------------------------
SELECT
    CAB.NUNOTA,
    CAB.NUMNOTA,
    CAB.DTNEG,
    PAR.NOMEPARC,
    CAB.AD_PROVISIONA,
    CASE WHEN EXISTS (
                SELECT 1
                  FROM TGFVAR VAR
                  JOIN TGFCAB DEST ON DEST.NUNOTA = VAR.NUNOTA
                 WHERE VAR.NUNOTAORIG = CAB.NUNOTA
                   AND DEST.TIPMOV = 'C'
              ) THEN 'Faturado' ELSE 'Não Faturado' END          AS FATURADO,
    CASE WHEN MAX(CASE WHEN LAN.INDESTORNADO IN ('N','F') THEN 1 END) = 1
         THEN 'S' ELSE 'N' END                                   AS PROVISAO_LANCADA,
    MIN(CASE WHEN LAN.INDESTORNADO IN ('N','F') THEN LAN.REFERENCIA END) AS DT_PROVISAO,
    -- Subconsulta para saber se o Estorno foi Lançado
    NVL((SELECT MAX('S')
           FROM TCBLAN EST
          WHERE EST.AD_NUNOTAORIG = CAB.NUNOTA
            AND EST.INDESTORNADO = 'S'), 'N')                    AS ESTORNO_LANCADO,
    -- Subconsulta para buscar a Data do Estorno
    (SELECT MIN(EST.REFERENCIA)
       FROM TCBLAN EST
      WHERE EST.AD_NUNOTAORIG = CAB.NUNOTA
        AND EST.INDESTORNADO = 'S')                              AS DT_ESTORNO,
    CAB.VLRNOTA
FROM TGFCAB CAB
JOIN TGFPAR PAR
  ON PAR.CODPARC = CAB.CODPARC
LEFT JOIN TCBINT TCI
  ON TCI.ORIGEM = 'E'
 AND TCI.NUNICO = CAB.NUNOTA
LEFT JOIN TCBLAN LAN
  ON LAN.CODEMP     = TCI.CODEMP
 AND LAN.REFERENCIA = TCI.REFERENCIA
 AND LAN.NUMLOTE    = TCI.NUMLOTE
 AND LAN.NUMLANC    = TCI.NUMLANC
WHERE CAB.TIPMOV = 'O'
  AND CAB.AD_PROVISIONA = 'S'
  AND CAB.DTNEG BETWEEN :P_PERIODO.INI AND :P_PERIODO.FIN
GROUP BY CAB.NUNOTA, CAB.NUMNOTA, CAB.DTNEG, PAR.NOMEPARC, CAB.AD_PROVISIONA, CAB.VLRNOTA
ORDER BY CAB.NUNOTA;
