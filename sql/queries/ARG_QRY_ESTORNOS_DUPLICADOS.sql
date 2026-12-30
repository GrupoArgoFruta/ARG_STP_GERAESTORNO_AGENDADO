-- ============================================================================
-- Consulta de REVISÃO (18/08/2026): quantifica o estrago do bug crítico
-- corrigido na CORREÇÃO 6 de ARG_STP_GERAESTORNO_AGENDADO.sql / CORREÇÃO 2
-- de ARG_STP_GERAESTORNO_MANUAL.sql - entre 14/08 e 18/08/2026 a idempotência
-- do estorno dependia de um texto que embutia a data de HOJE, então cada
-- execução da rotina (agendada ou botão manual) em dia diferente gerava
-- OUTRO estorno pro mesmo lançamento de origem, já lançado antes.
--
-- Objetivo: listar todo pedido de compra provisionado (AD_PROVISIONA='S')
-- que tem MAIS DE UM lançamento (NUMLANC) de estorno distinto pendurado no
-- mesmo AD_NUNOTAORIG - cada NUMLANC extra é uma duplicata gerada pelo bug.
-- Este script é SOMENTE LEITURA - nenhum DELETE/UPDATE aqui. Rode ANTES de
-- decidir com a contabilidade como corrigir os lançamentos já gravados
-- (provavelmente estornando as duplicatas, não apagando linha já postada -
-- decisão de negócio, não técnica).
--
-- NOTA sobre valores: cada NUMLANC de estorno tem 2+ linhas (débito e
-- crédito, TIPLANC D/R, mesmo valor em módulo - lançamento contábil sempre
-- balanceado). Pra não contar o mesmo lançamento em dobro, os totais abaixo
-- somam só as linhas TIPLANC='D' de cada NUMLANC. Confirme visualmente no
-- detalhe (consulta 1) antes de levar os totais pra contabilidade.
-- ============================================================================

-- 1) Detalhe: um NUMLANC de estorno por linha (só a perna 'D', pra não
--    duplicar visualmente débito/crédito do mesmo lançamento), pedido a
--    pedido, ordenado pra ficar fácil ver os NUMLANC repetidos do mesmo pedido.
SELECT
    CAB.NUNOTA                              AS NUNOTA_PEDIDO,
    CAB.NUMNOTA,
    NVL(PAR.RAZAOSOCIAL, PAR.NOMEPARC)      AS PARCEIRO,
    E.CODEMP,
    E.NUMLANC                                AS NUMLANC_ESTORNO,
    E.REFERENCIA                             AS REFERENCIA_ESTORNO,
    E.DTMOV                                  AS DTMOV_ESTORNO,
    E.VLRLANC,
    E.COMPLHIST,
    COUNT(*) OVER (PARTITION BY CAB.NUNOTA, E.CODEMP)       AS QTD_NUMLANC_ESTORNO_DO_PEDIDO
  FROM TGFCAB CAB
  JOIN SANKHYA.TCBLAN E
    ON E.AD_NUNOTAORIG = CAB.NUNOTA
   AND E.INDESTORNADO  = 'S'
   AND E.TIPLANC       = 'D'
  JOIN TGFPAR PAR ON PAR.CODPARC = CAB.CODPARC
 WHERE CAB.TIPMOV        = 'O'
   AND CAB.AD_PROVISIONA = 'S'
 ORDER BY CAB.NUNOTA, E.NUMLANC;

-- ---------------------------------------------------------------------------
-- 2) Resumo: só os pedidos com estorno duplicado (mais de um NUMLANC distinto
--    de estorno pro mesmo pedido) - quantos pedidos, quantos NUMLANC extras,
--    quanto em R$ isso representa (só perna 'D', ver nota acima).
-- ---------------------------------------------------------------------------
SELECT
    COUNT(DISTINCT CAB.NUNOTA)                                    AS QTD_PEDIDOS_COM_DUPLICATA,
    COUNT(DISTINCT E.NUMLANC || '/' || E.CODEMP || '/' || CAB.NUNOTA)
        - COUNT(DISTINCT CAB.NUNOTA)                              AS QTD_NUMLANC_EXTRAS,
    SUM(E.VLRLANC)                                                 AS VLR_TOTAL_ESTORNADO_PERNA_D
  FROM TGFCAB CAB
  JOIN SANKHYA.TCBLAN E
    ON E.AD_NUNOTAORIG = CAB.NUNOTA
   AND E.INDESTORNADO  = 'S'
   AND E.TIPLANC       = 'D'
 WHERE CAB.TIPMOV        = 'O'
   AND CAB.AD_PROVISIONA = 'S'
   AND CAB.NUNOTA IN (
         SELECT E2.AD_NUNOTAORIG
           FROM SANKHYA.TCBLAN E2
          WHERE E2.INDESTORNADO = 'S'
            AND E2.TIPLANC      = 'D'
            AND E2.AD_NUNOTAORIG IS NOT NULL
          GROUP BY E2.AD_NUNOTAORIG, E2.CODEMP
         HAVING COUNT(DISTINCT E2.NUMLANC) > 1
       );
