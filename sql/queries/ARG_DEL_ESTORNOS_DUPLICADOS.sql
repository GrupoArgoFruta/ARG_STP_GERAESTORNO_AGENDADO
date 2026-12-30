-- ############################################################################
-- HISTÓRICO: limpeza escrita para a produção de 18/08/2026. NÃO RODAR DE NOVO.
-- Os números e filtros abaixo valem só para os dados daquela data. A regra do
-- estorno mudou depois (correções 7 e 8). Guardado só como registro.
-- ############################################################################
-- ============================================================================
-- Limpeza (18/08/2026): apaga os estornos DUPLICADOS gerados pelo bug
-- corrigido na CORREÇÃO 6 de ARG_STP_GERAESTORNO_AGENDADO.sql / CORREÇÃO 2
-- de ARG_STP_GERAESTORNO_MANUAL.sql (idempotência dependia da data de hoje -
-- cada execução em dia diferente gerava outro estorno pro mesmo pedido).
--
-- Confirmado em produção (18/08/2026) via ARG_QRY_ESTORNOS_DUPLICADOS.sql:
-- 82 pedidos com estorno duplicado, 219 lançamentos (NUMLANC) que não
-- deveriam existir, ~R$1,47 milhão estornado só nesses pedidos.
--
-- ESTRATÉGIA (diferente de apagar tudo e deixar o job regerar): mantém o
-- estorno MAIS ANTIGO (MIN(NUMLANC)) de cada pedido - que é o estorno
-- correto, com a data histórica certa - e apaga só os NUMLANC extras. Isso
-- NÃO precisa resetar AD_GERAESTORNO (ele já está 'S' e continua correto,
-- o pedido já tem seu estorno) nem depende de rodar o job de novo. Cobre
-- TODOS os pedidos afetados, não só um lote específico (o estorno vai pro
-- mesmo NUMLOTE da origem - pedidos diferentes podem estar em lotes
-- diferentes).
--
-- ATENÇÃO:
--   - Rode ARG_QRY_ESTORNOS_DUPLICADOS.sql primeiro e confira o resultado.
--   - Este script NÃO tem COMMIT automático. Rode o DELETE, confira o
--     ROWCOUNT (deve ser exatamente 2x QTD_NUMLANC_EXTRAS da query de
--     revisão - cada NUMLANC de estorno tem pelo menos 2 linhas, D e R),
--     e só então dê COMMIT manualmente. Se algo parecer errado, ROLLBACK.
--   - NÃO precisa recompilar/deployar a procedure corrigida ANTES de rodar
--     esta limpeza - são independentes. Mas religue a Ação Agendada só
--     depois de compilar a procedure corrigida (ver conversa/README).
-- ============================================================================

-- 0) Prévia: lista o que seria apagado, pra revisar antes do DELETE
SELECT
    CAB.NUNOTA,
    CAB.NUMNOTA,
    E.CODEMP,
    E.NUMLANC,
    E.REFERENCIA,
    E.DTMOV,
    E.VLRLANC,
    E.TIPLANC,
    E.COMPLHIST
  FROM SANKHYA.TCBLAN E
  JOIN TGFCAB CAB ON CAB.NUNOTA = E.AD_NUNOTAORIG
 WHERE E.INDESTORNADO = 'S'
   AND E.AD_NUNOTAORIG IS NOT NULL
   AND CAB.TIPMOV = 'O'
   AND CAB.AD_PROVISIONA = 'S'
   AND E.NUMLANC <> (
         SELECT MIN(E2.NUMLANC)
           FROM SANKHYA.TCBLAN E2
          WHERE E2.AD_NUNOTAORIG = E.AD_NUNOTAORIG
            AND E2.CODEMP        = E.CODEMP
            AND E2.INDESTORNADO  = 'S'
       )
 ORDER BY CAB.NUNOTA, E.NUMLANC, E.SEQUENCIA;

-- 1) Apaga só os NUMLANC extras (mantém o MIN(NUMLANC) = estorno original
--    de cada pedido intocado)
DELETE FROM SANKHYA.TCBLAN E
 WHERE E.INDESTORNADO = 'S'
   AND E.AD_NUNOTAORIG IS NOT NULL
   AND EXISTS (
         SELECT 1 FROM TGFCAB CAB
          WHERE CAB.NUNOTA        = E.AD_NUNOTAORIG
            AND CAB.TIPMOV        = 'O'
            AND CAB.AD_PROVISIONA = 'S'
       )
   AND E.NUMLANC <> (
         SELECT MIN(E2.NUMLANC)
           FROM SANKHYA.TCBLAN E2
          WHERE E2.AD_NUNOTAORIG = E.AD_NUNOTAORIG
            AND E2.CODEMP        = E.CODEMP
            AND E2.INDESTORNADO  = 'S'
       );

-- Confira aqui: o ROWCOUNT deve bater com o número de linhas retornadas
-- pela consulta 0) acima.

-- COMMIT;   -- << só depois de conferir o ROWCOUNT e a consulta 0)
-- ROLLBACK; -- << se algo parecer errado
