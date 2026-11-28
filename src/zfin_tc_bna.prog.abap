*&---------------------------------------------------------------------*
*& Report ZFIN_TC_BNA
*&---------------------------------------------------------------------*
*& Carga automatica del dolar Banco Nacion (BNA) -> TCURR (G y B)
*&
*& DESCRIPCION
*&   Lee la cotizacion del dolar publicada por el Banco de la Nacion
*&   Argentina y graba:
*&     - Tipo compra (default G) = compra BNA
*&     - Tipo venta  (default B) = venta BNA
*&   con fecha de validez = fecha publicada por BNA, usando la BAPI
*&   estandar BAPI_EXCHANGERATE_CREATE (no escribe directo en tablas).
*&   Fuente seleccionable con checks (pagina Personas del BNA):
*&     - Sin tildar: dolar DIVISA  (tabla "Cotizacion Divisas")
*&     - Billete   : dolar BILLETE (tabla "Cotizacion Billetes")
*&     - Historico : DIVISA desde Cotizador/MonedasHistorico (opcional)
*&   Checks "Grabar COMPRA" / "Grabar VENTA" (tildados por defecto):
*&   permiten grabar solo uno de los dos tipos; el otro no se toca.
*&   Los tipos destino son editables (ej. M): para N tipos, una corrida
*&   por combinacion. Ayuda breve visible en la pantalla de seleccion.
*&   Si el valor vigente ya es igual, no graba nada (sin cambios).
*&   Sin popups: apto para job diario (SM36). Modo test solo muestra.
*&   La lectura del BNA esta en el include ZFIN_BNA_LEER.
*&
*& CONTROLES
*&   - Compra y venta > 0 y venta >= compra.
*&   - Si se graban ambas, tipo compra y tipo venta deben ser distintos
*&     (si no, la compra pisaria a la venta en el mismo tipo).
*&   - Desvio maximo contra el valor vigente (P_MAXDEV, %): si se
*&     supera, no graba (protege ante cambios en el HTML de la pagina).
*&   - Si algun tipo falla, no graba ninguno (rollback).
*&
*& COMPATIBILIDAD
*&   SAP ECC 6.0 (probado en EHP6, SAP_BASIS 731, kernel 722).
*&   Sin sintaxis 7.40+.
*&
*& REQUISITOS / DEPENDENCIAS
*&   1. Include ZFIN_BNA_LEER.
*&   2. Salida HTTPS y PSE SSL client Anonymous con la raiz del BNA
*&      (ver include).
*&   3. Tipos de cambio G y B definidos (OB07) y factores en TCURF
*&      (OBBS). Si no hay factores se usa 1:1.
*&   4. Autorizacion S_EXCHRATE.
*&
*& INSTALACION MANUAL (si no se usa abapGit)
*&   1. SE38: crear el include ZFIN_BNA_LEER y el programa ejecutable
*&      ZFIN_TC_BNA. No requiere textos de seleccion (COMMENT).
*&   2. SE93 (opcional): transaccion de reporte ZFIN_TC_BNA.
*&   3. SM36 (opcional): job diario, p. ej. lunes a viernes despues de
*&      las 17:00 (hora de actualizacion del BNA).
*&---------------------------------------------------------------------*
REPORT zfin_tc_bna LINE-SIZE 200.


TYPES: BEGIN OF ty_log,
         kurst    TYPE kurst_curr,
         anterior TYPE ukurs_curr,
         nuevo    TYPE ukurs_curr,
         type     TYPE bapi_mtype,
         message  TYPE bapi_msg,
       END OF ty_log.

DATA: gt_log    TYPE STANDARD TABLE OF ty_log,
      gs_log    TYPE ty_log,
      gv_fecha  TYPE sy-datum,
      gv_compra TYPE ukurs_curr,
      gv_venta  TYPE ukurs_curr,
      gv_errtxt TYPE string,
      gv_fuente TYPE c LENGTH 1,     "D divisa, B billete, H historico
      gv_error  TYPE abap_bool,
      gv_cambio TYPE abap_bool.

*----------------------------------------------------------------------*
* Pantalla de seleccion (textos via COMMENT, sin text elements)
*----------------------------------------------------------------------*
SELECTION-SCREEN BEGIN OF BLOCK b0 WITH FRAME.
SELECTION-SCREEN COMMENT /1(79) c_h1.
SELECTION-SCREEN COMMENT /1(79) c_h2.
SELECTION-SCREEN COMMENT /1(79) c_h3.
SELECTION-SCREEN END OF BLOCK b0.

SELECTION-SCREEN BEGIN OF BLOCK b1 WITH FRAME.
SELECTION-SCREEN BEGIN OF LINE.
SELECTION-SCREEN COMMENT 1(31) c_bill FOR FIELD p_bill.
SELECTION-SCREEN POSITION 33.
PARAMETERS p_bill AS CHECKBOX DEFAULT space.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN BEGIN OF LINE.
SELECTION-SCREEN COMMENT 1(31) c_hist FOR FIELD p_hist.
SELECTION-SCREEN POSITION 33.
PARAMETERS p_hist AS CHECKBOX DEFAULT space.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN BEGIN OF LINE.
SELECTION-SCREEN COMMENT 1(31) c_gc FOR FIELD p_gc.
SELECTION-SCREEN POSITION 33.
PARAMETERS p_gc AS CHECKBOX DEFAULT 'X'.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN BEGIN OF LINE.
SELECTION-SCREEN COMMENT 1(31) c_gv FOR FIELD p_gv.
SELECTION-SCREEN POSITION 33.
PARAMETERS p_gv AS CHECKBOX DEFAULT 'X'.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN BEGIN OF LINE.
SELECTION-SCREEN COMMENT 1(31) c_test FOR FIELD p_test.
SELECTION-SCREEN POSITION 33.
PARAMETERS p_test AS CHECKBOX DEFAULT space.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN BEGIN OF LINE.
SELECTION-SCREEN COMMENT 1(31) c_kc FOR FIELD p_kc.
SELECTION-SCREEN POSITION 33.
PARAMETERS p_kc TYPE kurst_curr DEFAULT 'G' OBLIGATORY.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN BEGIN OF LINE.
SELECTION-SCREEN COMMENT 1(31) c_kv FOR FIELD p_kv.
SELECTION-SCREEN POSITION 33.
PARAMETERS p_kv TYPE kurst_curr DEFAULT 'B' OBLIGATORY.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN BEGIN OF LINE.
SELECTION-SCREEN COMMENT 1(31) c_maxd FOR FIELD p_maxdev.
SELECTION-SCREEN POSITION 33.
PARAMETERS p_maxdev TYPE i DEFAULT 20 OBLIGATORY.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN END OF BLOCK b1.

SELECTION-SCREEN BEGIN OF BLOCK b2 WITH FRAME.
SELECTION-SCREEN BEGIN OF LINE.
SELECTION-SCREEN COMMENT 1(31) c_ssl FOR FIELD p_ssl.
SELECTION-SCREEN POSITION 33.
PARAMETERS p_ssl TYPE ssfapplssl DEFAULT 'ANONYM' OBLIGATORY.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN BEGIN OF LINE.
SELECTION-SCREEN COMMENT 1(31) c_fcur FOR FIELD p_fcur.
SELECTION-SCREEN POSITION 33.
PARAMETERS p_fcur TYPE fcurr_curr DEFAULT 'USD' OBLIGATORY.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN BEGIN OF LINE.
SELECTION-SCREEN COMMENT 1(31) c_tcur FOR FIELD p_tcur.
SELECTION-SCREEN POSITION 33.
PARAMETERS p_tcur TYPE tcurr_curr DEFAULT 'ARS' OBLIGATORY.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN END OF BLOCK b2.

*----------------------------------------------------------------------*
INITIALIZATION.
  c_h1 = 'AYUDA: la COMPRA se graba en "Tipo compra" y la VENTA en "Tipo venta".'.
  c_h2 = 'Un solo tipo: destilde el otro "Grabar" e indique el tipo (ej. M).'.
  c_h3 = 'Varios tipos: una corrida por combinacion (variantes o pasos de job SM36).'.
  c_bill = 'Usar dolar BILLETE (no divisa)'.
  c_hist = 'Divisa desde MonedasHistorico'.
  c_test = 'Modo test (no graba)'.
  c_gc   = 'Grabar COMPRA (tipo compra)'.
  c_gv   = 'Grabar VENTA (tipo venta)'.
  c_kc   = 'Tipo de cambio compra'.
  c_kv   = 'Tipo de cambio venta'.
  c_maxd = 'Desvio maximo permitido (%)'.
  c_ssl  = 'SSL client PSE (STRUST)'.
  c_fcur = 'Moneda extranjera'.
  c_tcur = 'Moneda local'.

*----------------------------------------------------------------------*
AT SELECTION-SCREEN.
  IF p_gc = abap_false AND p_gv = abap_false.
    MESSAGE 'Marcar al menos una cotizacion a grabar' TYPE 'E'.
  ENDIF.
  IF p_gc = abap_true AND p_gv = abap_true AND p_kc = p_kv.
    MESSAGE 'Tipo compra y venta iguales: la venta pisaria a la compra' TYPE 'E'.
  ENDIF.
  IF p_bill = abap_true AND p_hist = abap_true.
    MESSAGE 'MonedasHistorico es solo para divisa: destilde BILLETE' TYPE 'E'.
  ENDIF.

*----------------------------------------------------------------------*
START-OF-SELECTION.
  IF p_bill = abap_true.
    gv_fuente = 'B'.
  ELSEIF p_hist = abap_true.
    gv_fuente = 'H'.
  ELSE.
    gv_fuente = 'D'.
  ENDIF.
  PERFORM bna_leer_fuente USING gv_fuente p_ssl
                          CHANGING gv_fecha gv_compra gv_venta gv_errtxt.
  IF gv_errtxt IS NOT INITIAL.
    MESSAGE gv_errtxt TYPE 'E'.
  ENDIF.
  PERFORM validar.
  IF p_gc = abap_true.
    PERFORM grabar USING p_kc gv_compra.
  ENDIF.
  IF p_gv = abap_true.
    PERFORM grabar USING p_kv gv_venta.
  ENDIF.
  PERFORM commit_o_rollback.
  PERFORM mostrar_log.

*&---------------------------------------------------------------------*
*& Control de desvio contra el valor vigente
*&---------------------------------------------------------------------*
FORM validar.
  DATA: lv_act TYPE ukurs_curr,
        lv_new TYPE ukurs_curr,
        lv_dev TYPE p LENGTH 9 DECIMALS 2.

* Se controla la venta; si no se graba venta, la compra
  IF p_gv = abap_true.
    PERFORM leer_tc USING p_kv gv_fecha CHANGING lv_act.
    lv_new = gv_venta.
  ELSE.
    PERFORM leer_tc USING p_kc gv_fecha CHANGING lv_act.
    lv_new = gv_compra.
  ENDIF.
  IF lv_act > 0.
    lv_dev = abs( lv_new - lv_act ) * 100 / lv_act.
    IF lv_dev > p_maxdev.
      MESSAGE e398(00) WITH 'Desvio' lv_dev '% supera el maximo; no se graba' ''.
    ENDIF.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*& Cotizacion vigente (moneda local por 1 unidad extranjera)
*&---------------------------------------------------------------------*
FORM leer_tc USING    iv_kurst TYPE kurst_curr
                      iv_fecha TYPE sy-datum
             CHANGING cv_rate  TYPE ukurs_curr.
  DATA: lv_rate TYPE ukurs_curr,
        lv_ff   TYPE ffact_curr,
        lv_lf   TYPE tfact_curr.
  CLEAR cv_rate.
  CALL FUNCTION 'READ_EXCHANGE_RATE'
    EXPORTING
      date             = iv_fecha
      foreign_currency = p_fcur
      local_currency   = p_tcur
      type_of_rate     = iv_kurst
    IMPORTING
      exchange_rate    = lv_rate
      foreign_factor   = lv_ff
      local_factor     = lv_lf
    EXCEPTIONS
      OTHERS           = 1.
  IF sy-subrc = 0 AND lv_ff <> 0.
    cv_rate = lv_rate * lv_lf / lv_ff.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*& Graba un tipo de cambio via BAPI (crea o actualiza)
*&---------------------------------------------------------------------*
FORM grabar USING iv_kurst TYPE kurst_curr
                  iv_rate  TYPE ukurs_curr.
  DATA: ls_rate  TYPE bapi1093_0,
        ls_ret   TYPE bapiret2,
        lv_gdatu TYPE gdatu_inv.

  CLEAR gs_log.
  gs_log-kurst = iv_kurst.
  gs_log-nuevo = iv_rate.
  PERFORM leer_tc USING iv_kurst gv_fecha CHANGING gs_log-anterior.

  IF gs_log-anterior = iv_rate.
    gs_log-type    = 'S'.
    gs_log-message = 'Sin cambios'.
    APPEND gs_log TO gt_log.
    RETURN.
  ENDIF.
  IF p_test = abap_true.
    gs_log-type    = 'W'.
    gs_log-message = 'Modo test: no grabado'.
    APPEND gs_log TO gt_log.
    RETURN.
  ENDIF.

* Factores vigentes de TCURF (lectura); si no hay, 1:1
  CONVERT DATE gv_fecha INTO INVERTED-DATE lv_gdatu.
  SELECT ffact tfact FROM tcurf UP TO 1 ROWS
    INTO (ls_rate-from_factor, ls_rate-to_factor)
    WHERE kurst = iv_kurst
      AND fcurr = p_fcur
      AND tcurr = p_tcur
      AND gdatu >= lv_gdatu
    ORDER BY gdatu.
  ENDSELECT.
  IF sy-subrc <> 0 OR ls_rate-from_factor IS INITIAL.
    ls_rate-from_factor = 1.
    ls_rate-to_factor   = 1.
  ENDIF.

  ls_rate-rate_type  = iv_kurst.
  ls_rate-from_curr  = p_fcur.
  ls_rate-to_currncy = p_tcur.
  ls_rate-valid_from = gv_fecha.
  ls_rate-exch_rate  = iv_rate * ls_rate-from_factor / ls_rate-to_factor.

  CALL FUNCTION 'BAPI_EXCHANGERATE_CREATE'
    EXPORTING
      exch_rate = ls_rate
      upd_allow = abap_true
    IMPORTING
      return    = ls_ret.

  gs_log-type    = ls_ret-type.
  gs_log-message = ls_ret-message.
  IF ls_ret-type IS INITIAL.
    gs_log-type    = 'S'.
    gs_log-message = 'OK'.
  ENDIF.
  IF ls_ret-type CA 'EA'.
    gv_error = abap_true.
  ELSE.
    gv_cambio = abap_true.
  ENDIF.
  APPEND gs_log TO gt_log.
ENDFORM.

*&---------------------------------------------------------------------*
FORM commit_o_rollback.
  CHECK p_test = abap_false.
  IF gv_error = abap_true.
    CALL FUNCTION 'BAPI_TRANSACTION_ROLLBACK'.
  ELSEIF gv_cambio = abap_true.
    CALL FUNCTION 'BAPI_TRANSACTION_COMMIT'
      EXPORTING
        wait = abap_true.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
FORM mostrar_log.
  DATA: lv_f    TYPE c LENGTH 10,
        lv_r2   TYPE p LENGTH 15 DECIMALS 2,
        lv_tipo TYPE string.

  WRITE gv_fecha TO lv_f DD/MM/YYYY.
  CASE gv_fuente.
    WHEN 'B'. lv_tipo = 'BILLETE'.
    WHEN 'H'. lv_tipo = 'DIVISA (HISTORICO)'.
    WHEN OTHERS. lv_tipo = 'DIVISA'.
  ENDCASE.
  FORMAT INTENSIFIED ON.
  WRITE: / 'Dolar', lv_tipo, 'BNA', p_fcur, '->', p_tcur,
           '- fecha cotizacion', lv_f.
  FORMAT INTENSIFIED OFF.
  IF p_test = abap_true.
    WRITE: / '*** MODO TEST: no se grabo nada ***'.
  ENDIF.
  ULINE.
  WRITE: / 'Tipo', 8 'Anterior', 28 'Nuevo', 48 'Resultado'.
  ULINE.
  LOOP AT gt_log INTO gs_log.
    WRITE / gs_log-kurst.
    lv_r2 = gs_log-anterior.
    WRITE AT 8(18) lv_r2.
    lv_r2 = gs_log-nuevo.
    WRITE AT 28(18) lv_r2.
    IF gs_log-type CA 'EA'.
      FORMAT COLOR COL_NEGATIVE.
    ELSEIF gs_log-type = 'W'.
      FORMAT COLOR COL_TOTAL.
    ELSE.
      FORMAT COLOR COL_POSITIVE.
    ENDIF.
    WRITE AT 48 gs_log-message.
    FORMAT COLOR OFF.
    IF sy-batch = abap_true.
      MESSAGE s398(00) WITH gs_log-kurst gs_log-message '' ''.
    ENDIF.
  ENDLOOP.
  ULINE.
  IF gv_error = abap_true.
    WRITE / 'Hubo errores: no se grabo ningun tipo de cambio.'.
  ENDIF.
ENDFORM.

*----------------------------------------------------------------------*
* Lectura BNA (FORM bna_leer_fuente)
*----------------------------------------------------------------------*
INCLUDE zfin_bna_leer.
