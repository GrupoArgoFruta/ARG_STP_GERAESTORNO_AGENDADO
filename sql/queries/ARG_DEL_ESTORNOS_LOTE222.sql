-- ############################################################################
-- HISTÓRICO: limpeza escrita para a produção de 18/08/2026. NÃO RODAR DE NOVO.
-- Os números e filtros abaixo valem só para os dados daquela data. A regra do
-- estorno mudou depois (correções 7 e 8). Guardado só como registro.
-- ############################################################################
-- ============================================================================
-- Limpeza (18/08/2026) - variante "apaga tudo do lote e deixa regerar",
-- validada contra dado real de produção nesta data.
--
-- CONFIRMADO via DBExplorer: em produção, TODOS os estornos deste fluxo
-- (ARG_STP_GERAESTORNO_AGENDADO/MANUAL) estão em CODEMP=1, NUMLOTE=222 -
-- 836 linhas, 85 pedidos distintos (82 com duplicata + 3 com só o estorno
-- correto). O filtro abaixo bate exatamente com essas 836 linhas, nem uma
-- a mais nem a menos (conferido: todas têm AD_NUNOTAORIG preenchido).
--
-- ACHADO SEPARADO (NÃO tratar aqui): existem 113 pedidos com
-- AD_GERAESTORNO='S', mas só 85 têm estorno de fato gravado em TCBLAN hoje.
-- Os outros 28 pedidos têm a flag 'S' sem nenhum lançamento de estorno
-- correspondente - provavelmente resquício de quando a flag era só
-- informativa (sem trava de entrada). NÃO resetar a flag desses 28 nesta
-- limpeza - o UPDATE abaixo é escopado só nos pedidos que de fato têm linha
-- em TCBLAN neste lote, não em todo AD_GERAESTORNO='S'. Investigar os 28
-- separadamente com a contabilidade antes de decidir o que fazer com eles.
--
-- DIFERENÇA vs ARG_DEL_ESTORNOS_DUPLICADOS.sql: aquele script mantém o
-- estorno original (MIN(NUMLANC)) de cada pedido e apaga só os extras - não
-- precisa resetar flag nem depender do job rodar de novo. Este aqui apaga
-- TUDO (inclusive o estorno correto) e depende da procedure corrigida
-- rodar de novo pra regerar - por isso o reset de AD_GERAESTORNO é
-- OBRIGATÓRIO, e o DTMOV do estorno regerado vai ser a data em que o job
-- rodar de novo, não a data histórica original (REFERENCIA/competência não
-- muda, só o DTMOV).
--
-- ATENÇÃO: sem COMMIT automático. Rode os dois comandos NA ORDEM abaixo
-- (UPDATE antes do DELETE, enquanto as linhas de TCBLAN ainda existem pra
-- identificar os 85 pedidos), confira os ROWCOUNTs, e só então COMMIT.
-- ============================================================================

-- 1) Reseta AD_GERAESTORNO só dos pedidos que têm estorno neste lote
--    (roda ANTES do DELETE)
UPDATE TGFCAB CAB
   SET AD_GERAESTORNO = 'N'
 WHERE CAB.TIPMOV = 'O'
   AND CAB.AD_PROVISIONA = 'S'
   AND EXISTS (
         SELECT 1 FROM SANKHYA.TCBLAN E
          WHERE E.AD_NUNOTAORIG = CAB.NUNOTA
            AND E.NUMLOTE       = 222
            AND E.CODEMP        = 1
            AND E.INDESTORNADO  = 'S'
            AND E.COMPLHIST LIKE 'ESTORNO %'
       );

-- Confira: ROWCOUNT deve ser 85.

-- 2) Apaga os estornos do lote (seu DELETE original, escopo já validado)
DELETE FROM SANKHYA.TCBLAN
 WHERE NUMLOTE = 222 AND CODEMP = 1
   AND INDESTORNADO = 'S'
   AND COMPLHIST LIKE 'ESTORNO %';

-- Confira: ROWCOUNT deve ser 836.

-- COMMIT;   -- << só depois de conferir os dois ROWCOUNTs acima
-- ROLLBACK; -- << se algo parecer errado
