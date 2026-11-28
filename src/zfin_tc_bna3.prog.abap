*&---------------------------------------------------------------------*
*& Report ZFIN_TC_BNA3
*&---------------------------------------------------------------------*
*& Carga de hasta 3 tipos de cambio del Banco Nacion (BNA) en una corrida
*&
*& DESCRIPCION
*&   Cada linea activa graba UN tipo de cambio en TCURR con un valor del
*&   BNA, usando la BAPI estandar BAPI_EXCHANGERATE_CREATE:
*&     - Fuente: Divisa  (pagina Personas, "Cotizacion Divisas")
*&               Billete (pagina Personas, "Cotizacion Billetes")
*&               Divisa Historico (Cotizador/MonedasHistorico, opcional)
*&     - Valor : Compra o Venta
*&     - Tipo  : tipo de cambio destino (OB07)
*&   Fecha de validez = fecha publicada por el BNA para esa fuente.
*&   Cada pagina del BNA se lee una sola vez por corrida (Divisa y
*&   Billete salen de la misma pagina Personas).
*&   Valores por defecto (ejemplo):
*&     Linea 1: Divisa  / Compra -> ZDC
*&     Linea 2: Divisa  / Venta  -> ZDV
*&     Linea 3: Billete / Venta  -> ZBV
*&   Ajustar los tipos a los de su sistema (o guardar variantes).
*&   Sin popups: apto para job diario (SM36). Modo test solo muestra.
*&   La lectura del BNA esta en el include ZFIN_BNA_LEER.
*&
*& CONTROLES
*&   - Al menos una linea activa, con tipo de cambio informado.
*&   - El mismo tipo no puede repetirse en dos lineas activas.
*&   - Desvio maximo contra el valor vigente (P_MAXDEV, %), por linea:
*&     si alguna lo supera, no se graba ninguna.
*&   - Si el valor vigente ya es igual: "Sin cambios".
*&   - Si algun tipo falla al grabar, no graba ninguno (rollback).
*&
*& COMPATIBILIDAD
*&   SAP ECC 6.0 (probado en EHP6, SAP_BASIS 731, kernel 722).
*&   Sin sintaxis 7.40+.
*&
*& REQUISITOS / DEPENDENCIAS
*&   1. Include ZFIN_BNA_LEER.
*&   2. Salida HTTPS y PSE SSL client Anonymous con la raiz del BNA
*&      (ver include).
*&   3. Tipos de cambio destino definidos (OB07) y factores en TCURF
*&      (OBBS). Si no hay factores se usa 1:1.
*&   4. Autorizacion S_EXCHRATE.
*&---------------------------------------------------------------------*
REPORT zfin_tc_bna3 LINE-SIZE 200.

TYPE-POOLS vrm.

TYPES: BEGIN OF ty_lin,
         nro      TYPE i,
         fuente   TYPE c LENGTH 1,     "D divisa, B billete, H historico
         lado     TYPE c LENGTH 1,     "C = compra, V = venta
         kurst    TYPE kurst_curr,
         fecha    TYPE sy-datum,
         anterior TYPE ukurs_curr,
         nuevo    TYPE ukurs_curr,
         type     TYPE bapi_mtype,
         message  TYPE bapi_msg,
       END OF ty_lin.

DATA: gt_lin    TYPE STANDARD TABLE OF ty_lin,
      gs_lin    TYPE ty_lin,
      gv_error  TYPE abap_bool,
      gv_cambio TYPE abap_bool,
* Cotizaciones leidas por fuente
      gv_d_ok   TYPE abap_bool,
      gv_d_fec  TYPE sy-datum,
      gv_d_c    TYPE ukurs_curr,
      gv_d_v    TYPE ukurs_curr,
      gv_b_ok   TYPE abap_bool,
      gv_b_fec  TYPE sy-datum,
      gv_b_c    TYPE ukurs_curr,
      gv_b_v    TYPE ukurs_curr,
      gv_h_ok   TYPE abap_bool,
      gv_h_fec  TYPE sy-datum,
      gv_h_c    TYPE ukurs_curr,
      gv_h_v    TYPE ukurs_curr.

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
SELECTION-SCREEN COMMENT 1(8) c_l1 FOR FIELD p_a1.
PARAMETERS p_a1 AS CHECKBOX DEFAULT 'X'.
SELECTION-SCREEN COMMENT 12(7) c_f1 FOR FIELD p_f1.
SELECTION-SCREEN POSITION 20.
PARAMETERS p_f1 TYPE c LENGTH 1 AS LISTBOX VISIBLE LENGTH 18 DEFAULT 'D'.
SELECTION-SCREEN COMMENT 41(6) c_s1 FOR FIELD p_s1.
SELECTION-SCREEN POSITION 48.
PARAMETERS p_s1 TYPE c LENGTH 1 AS LISTBOX VISIBLE LENGTH 9 DEFAULT 'C'.
SELECTION-SCREEN COMMENT 62(5) c_k1 FOR FIELD p_k1.
SELECTION-SCREEN POSITION 68.
PARAMETERS p_k1 TYPE kurst_curr DEFAULT 'ZDC'.
SELECTION-SCREEN END OF LINE.

SELECTION-SCREEN BEGIN OF LINE.
SELECTION-SCREEN COMMENT 1(8) c_l2 FOR FIELD p_a2.
PARAMETERS p_a2 AS CHECKBOX DEFAULT 'X'.
SELECTION-SCREEN COMMENT 12(7) c_f2 FOR FIELD p_f2.
SELECTION-SCREEN POSITION 20.
PARAMETERS p_f2 TYPE c LENGTH 1 AS LISTBOX VISIBLE LENGTH 18 DEFAULT 'D'.
SELECTION-SCREEN COMMENT 41(6) c_s2 FOR FIELD p_s2.
SELECTION-SCREEN POSITION 48.
PARAMETERS p_s2 TYPE c LENGTH 1 AS LISTBOX VISIBLE LENGTH 9 DEFAULT 'V'.
SELECTION-SCREEN COMMENT 62(5) c_k2 FOR FIELD p_k2.
SELECTION-SCREEN POSITION 68.
PARAMETERS p_k2 TYPE kurst_curr DEFAULT 'ZDV'.
SELECTION-SCREEN END OF LINE.

SELECTION-SCREEN BEGIN OF LINE.
SELECTION-SCREEN COMMENT 1(8) c_l3 FOR FIELD p_a3.
PARAMETERS p_a3 AS CHECKBOX DEFAULT 'X'.
SELECTION-SCREEN COMMENT 12(7) c_f3 FOR FIELD p_f3.
SELECTION-SCREEN POSITION 20.
PARAMETERS p_f3 TYPE c LENGTH 1 AS LISTBOX VISIBLE LENGTH 18 DEFAULT 'B'.
SELECTION-SCREEN COMMENT 41(6) c_s3 FOR FIELD p_s3.
SELECTION-SCREEN POSITION 48.
PARAMETERS p_s3 TYPE c LENGTH 1 AS LISTBOX VISIBLE LENGTH 9 DEFAULT 'V'.
SELECTION-SCREEN COMMENT 62(5) c_k3 FOR FIELD p_k3.
SELECTION-SCREEN POSITION 68.
PARAMETERS p_k3 TYPE kurst_curr DEFAULT 'ZBV'.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN END OF BLOCK b1.

SELECTION-SCREEN BEGIN OF BLOCK b2 WITH FRAME.
SELECTION-SCREEN BEGIN OF LINE.
SELECTION-SCREEN COMMENT 1(31) c_test FOR FIELD p_test.
SELECTION-SCREEN POSITION 33.
PARAMETERS p_test AS CHECKBOX DEFAULT space.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN BEGIN OF LINE.
SELECTION-SCREEN COMMENT 1(31) c_maxd FOR FIELD p_maxdev.
SELECTION-SCREEN POSITION 33.
PARAMETERS p_maxdev TYPE i DEFAULT 20 OBLIGATORY.
SELECTION-SCREEN END OF LINE.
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
  c_h1 = 'AYUDA: cada linea activa graba UN tipo de cambio con un valor del BNA.'.
  c_h2 = 'Fuente: Divisa/Billete (Personas) o Historico. Valor: Compra/Venta.'.
  c_h3 = 'Las lineas se graban juntas: si una falla, no se graba ninguna.'.
  c_l1 = 'Linea 1'.
  c_l2 = 'Linea 2'.
  c_l3 = 'Linea 3'.
  c_f1 = 'Fuente'.
  c_f2 = 'Fuente'.
  c_f3 = 'Fuente'.
  c_s1 = 'Valor'.
  c_s2 = 'Valor'.
  c_s3 = 'Valor'.
  c_k1 = 'Tipo'.
  c_k2 = 'Tipo'.
  c_k3 = 'Tipo'.
  c_test = 'Modo test (no graba)'.
  c_maxd = 'Desvio maximo permitido (%)'.
  c_ssl  = 'SSL client PSE (STRUST)'.
  c_fcur = 'Moneda extranjera'.
  c_tcur = 'Moneda local'.

*----------------------------------------------------------------------*
AT SELECTION-SCREEN OUTPUT.
  PERFORM set_lb_fuente USING 'P_F1'.
  PERFORM set_lb_fuente USING 'P_F2'.
  PERFORM set_lb_fuente USING 'P_F3'.
  PERFORM set_lb_lado   USING 'P_S1'.
  PERFORM set_lb_lado   USING 'P_S2'.
  PERFORM set_lb_lado   USING 'P_S3'.

*----------------------------------------------------------------------*
AT SELECTION-SCREEN.
  PERFORM armar_lineas.

*----------------------------------------------------------------------*
START-OF-SELECTION.
  PERFORM armar_lineas.
  PERFORM leer_fuentes.
  PERFORM completar_lineas.
  PERFORM validar_desvio.
  PERFORM grabar_lineas.
  PERFORM commit_o_rollback.
  PERFORM mostrar_log.

*&---------------------------------------------------------------------*
*& Valores de los listbox
*&---------------------------------------------------------------------*
FORM set_lb_fuente USING iv_id TYPE vrm_id.
  DATA: lt_val TYPE vrm_values,
        ls_val TYPE vrm_value.
  ls_val-key = 'D'. ls_val-text = 'Divisa'.  APPEND ls_val TO lt_val.
  ls_val-key = 'B'. ls_val-text = 'Billete'. APPEND ls_val TO lt_val.
  ls_val-key = 'H'. ls_val-text = 'Divisa Historico'. APPEND ls_val TO lt_val.
  CALL FUNCTION 'VRM_SET_VALUES'
    EXPORTING
      id     = iv_id
      values = lt_val
    EXCEPTIONS
      OTHERS = 1.
ENDFORM.

FORM set_lb_lado USING iv_id TYPE vrm_id.
  DATA: lt_val TYPE vrm_values,
        ls_val TYPE vrm_value.
  ls_val-key = 'C'. ls_val-text = 'Compra'. APPEND ls_val TO lt_val.
  ls_val-key = 'V'. ls_val-text = 'Venta'.  APPEND ls_val TO lt_val.
  CALL FUNCTION 'VRM_SET_VALUES'
    EXPORTING
      id     = iv_id
      values = lt_val
    EXCEPTIONS
      OTHERS = 1.
ENDFORM.

*&---------------------------------------------------------------------*
*& Arma la tabla de lineas activas y valida la configuracion
*&---------------------------------------------------------------------*
FORM armar_lineas.
  CLEAR gt_lin.
  PERFORM agregar_linea USING 1 p_a1 p_f1 p_s1 p_k1.
  PERFORM agregar_linea USING 2 p_a2 p_f2 p_s2 p_k2.
  PERFORM agregar_linea USING 3 p_a3 p_f3 p_s3 p_k3.

  IF gt_lin IS INITIAL.
    MESSAGE 'Active al menos una linea' TYPE 'E'.
  ENDIF.
ENDFORM.

FORM agregar_linea USING iv_nro    TYPE i
                         iv_activa TYPE c
                         iv_fuente TYPE c
                         iv_lado   TYPE c
                         iv_kurst  TYPE kurst_curr.
  CHECK iv_activa = abap_true.
  IF iv_fuente IS INITIAL OR iv_lado IS INITIAL.
    MESSAGE e398(00) WITH 'Linea' iv_nro ': falta fuente o valor' ''.
  ENDIF.
  IF iv_kurst IS INITIAL.
    MESSAGE e398(00) WITH 'Linea' iv_nro ': falta el tipo de cambio' ''.
  ENDIF.
  READ TABLE gt_lin TRANSPORTING NO FIELDS WITH KEY kurst = iv_kurst.
  IF sy-subrc = 0.
    MESSAGE e398(00) WITH 'El tipo' iv_kurst 'esta repetido en dos lineas' ''.
  ENDIF.
  CLEAR gs_lin.
  gs_lin-nro    = iv_nro.
  gs_lin-fuente = iv_fuente.
  gs_lin-lado   = iv_lado.
  gs_lin-kurst  = iv_kurst.
  APPEND gs_lin TO gt_lin.
ENDFORM.

*&---------------------------------------------------------------------*
*& Lee del BNA solo las fuentes que se usan. Divisa y Billete salen de
*& la pagina Personas: se descarga una sola vez para ambas.
*&---------------------------------------------------------------------*
FORM leer_fuentes.
  DATA: lv_err  TYPE string,
        lv_url  TYPE string,
        lv_html TYPE string,
        lv_d    TYPE abap_bool,
        lv_b    TYPE abap_bool.

  READ TABLE gt_lin TRANSPORTING NO FIELDS WITH KEY fuente = 'D'.
  IF sy-subrc = 0. lv_d = abap_true. ENDIF.
  READ TABLE gt_lin TRANSPORTING NO FIELDS WITH KEY fuente = 'B'.
  IF sy-subrc = 0. lv_b = abap_true. ENDIF.

  IF lv_d = abap_true OR lv_b = abap_true.
    PERFORM bna_url USING 'D' CHANGING lv_url lv_err.
    IF lv_err IS INITIAL.
      PERFORM bna_http USING lv_url p_ssl CHANGING lv_html lv_err.
    ENDIF.
    IF lv_err IS NOT INITIAL.
      MESSAGE lv_err TYPE 'E'.
    ENDIF.
    IF lv_d = abap_true.
      PERFORM bna_parse USING lv_html 'D'
                        CHANGING gv_d_fec gv_d_c gv_d_v lv_err.
      IF lv_err IS NOT INITIAL.
        MESSAGE lv_err TYPE 'E'.
      ENDIF.
      gv_d_ok = abap_true.
    ENDIF.
    IF lv_b = abap_true.
      PERFORM bna_parse USING lv_html 'B'
                        CHANGING gv_b_fec gv_b_c gv_b_v lv_err.
      IF lv_err IS NOT INITIAL.
        MESSAGE lv_err TYPE 'E'.
      ENDIF.
      gv_b_ok = abap_true.
    ENDIF.
  ENDIF.

  READ TABLE gt_lin TRANSPORTING NO FIELDS WITH KEY fuente = 'H'.
  IF sy-subrc = 0.
    PERFORM bna_leer_fuente USING 'H' p_ssl
                            CHANGING gv_h_fec gv_h_c gv_h_v lv_err.
    IF lv_err IS NOT INITIAL.
      MESSAGE lv_err TYPE 'E'.
    ENDIF.
    gv_h_ok = abap_true.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*& Asigna fecha y valor a cada linea y lee el valor vigente
*&---------------------------------------------------------------------*
FORM completar_lineas.
  FIELD-SYMBOLS <l> TYPE ty_lin.
  LOOP AT gt_lin ASSIGNING <l>.
    CASE <l>-fuente.
      WHEN 'D'.
        <l>-fecha = gv_d_fec.
        IF <l>-lado = 'C'. <l>-nuevo = gv_d_c. ELSE. <l>-nuevo = gv_d_v. ENDIF.
      WHEN 'B'.
        <l>-fecha = gv_b_fec.
        IF <l>-lado = 'C'. <l>-nuevo = gv_b_c. ELSE. <l>-nuevo = gv_b_v. ENDIF.
      WHEN 'H'.
        <l>-fecha = gv_h_fec.
        IF <l>-lado = 'C'. <l>-nuevo = gv_h_c. ELSE. <l>-nuevo = gv_h_v. ENDIF.
    ENDCASE.
    PERFORM leer_tc USING <l>-kurst <l>-fecha CHANGING <l>-anterior.
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
*& Control de desvio por linea (antes de grabar nada)
*&---------------------------------------------------------------------*
FORM validar_desvio.
  DATA lv_dev TYPE p LENGTH 9 DECIMALS 2.
  FIELD-SYMBOLS <l> TYPE ty_lin.
  LOOP AT gt_lin ASSIGNING <l>.
    CHECK <l>-anterior > 0.
    lv_dev = abs( <l>-nuevo - <l>-anterior ) * 100 / <l>-anterior.
    IF lv_dev > p_maxdev.
      MESSAGE e398(00) WITH 'Linea' <l>-nro ': desvio supera el maximo' '- no se graba nada'.
    ENDIF.
  ENDLOOP.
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
*& Graba cada linea via BAPI (crea o actualiza)
*&---------------------------------------------------------------------*
FORM grabar_lineas.
  DATA: ls_rate  TYPE bapi1093_0,
        ls_ret   TYPE bapiret2,
        lv_gdatu TYPE gdatu_inv.
  FIELD-SYMBOLS <l> TYPE ty_lin.

  LOOP AT gt_lin ASSIGNING <l>.
    IF <l>-anterior = <l>-nuevo.
      <l>-type    = 'S'.
      <l>-message = 'Sin cambios'.
      CONTINUE.
    ENDIF.
    IF p_test = abap_true.
      <l>-type    = 'W'.
      <l>-message = 'Modo test: no grabado'.
      CONTINUE.
    ENDIF.

    CLEAR: ls_rate, ls_ret.
*   Factores vigentes de TCURF (lectura); si no hay, 1:1
    CONVERT DATE <l>-fecha INTO INVERTED-DATE lv_gdatu.
    SELECT ffact tfact FROM tcurf UP TO 1 ROWS
      INTO (ls_rate-from_factor, ls_rate-to_factor)
      WHERE kurst = <l>-kurst
        AND fcurr = p_fcur
        AND tcurr = p_tcur
        AND gdatu >= lv_gdatu
      ORDER BY gdatu.
    ENDSELECT.
    IF sy-subrc <> 0 OR ls_rate-from_factor IS INITIAL.
      ls_rate-from_factor = 1.
      ls_rate-to_factor   = 1.
    ENDIF.

    ls_rate-rate_type  = <l>-kurst.
    ls_rate-from_curr  = p_fcur.
    ls_rate-to_currncy = p_tcur.
    ls_rate-valid_from = <l>-fecha.
    ls_rate-exch_rate  = <l>-nuevo * ls_rate-from_factor / ls_rate-to_factor.

    CALL FUNCTION 'BAPI_EXCHANGERATE_CREATE'
      EXPORTING
        exch_rate = ls_rate
        upd_allow = abap_true
      IMPORTING
        return    = ls_ret.

    <l>-type    = ls_ret-type.
    <l>-message = ls_ret-message.
    IF ls_ret-type IS INITIAL.
      <l>-type    = 'S'.
      <l>-message = 'OK'.
    ENDIF.
    IF ls_ret-type CA 'EA'.
      gv_error = abap_true.
    ELSE.
      gv_cambio = abap_true.
    ENDIF.
  ENDLOOP.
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
        lv_fte  TYPE c LENGTH 9,
        lv_lado TYPE c LENGTH 6,
        lv_nro  TYPE c LENGTH 3.

  FORMAT INTENSIFIED ON.
  WRITE: / 'Cotizaciones BNA', p_fcur, '->', p_tcur.
  FORMAT INTENSIFIED OFF.
  IF gv_d_ok = abap_true.
    WRITE gv_d_fec TO lv_f DD/MM/YYYY.
    WRITE: / 'Divisa    - fecha', lv_f, '- compra'.
    lv_r2 = gv_d_c. WRITE lv_r2.
    WRITE '- venta'.
    lv_r2 = gv_d_v. WRITE lv_r2.
  ENDIF.
  IF gv_b_ok = abap_true.
    WRITE gv_b_fec TO lv_f DD/MM/YYYY.
    WRITE: / 'Billete   - fecha', lv_f, '- compra'.
    lv_r2 = gv_b_c. WRITE lv_r2.
    WRITE '- venta'.
    lv_r2 = gv_b_v. WRITE lv_r2.
  ENDIF.
  IF gv_h_ok = abap_true.
    WRITE gv_h_fec TO lv_f DD/MM/YYYY.
    WRITE: / 'Historico - fecha', lv_f, '- compra'.
    lv_r2 = gv_h_c. WRITE lv_r2.
    WRITE '- venta'.
    lv_r2 = gv_h_v. WRITE lv_r2.
  ENDIF.
  IF p_test = abap_true.
    WRITE: / '*** MODO TEST: no se grabo nada ***'.
  ENDIF.
  ULINE.
  WRITE: / 'Lin', 5 'Fuente', 15 'Valor', 22 'Tipo', 28 'Fecha',
           40 'Anterior', 58 'Nuevo', 76 'Resultado'.
  ULINE.
  LOOP AT gt_lin INTO gs_lin.
    CASE gs_lin-fuente.
      WHEN 'D'. lv_fte = 'Divisa'.
      WHEN 'B'. lv_fte = 'Billete'.
      WHEN 'H'. lv_fte = 'Historico'.
    ENDCASE.
    IF gs_lin-lado = 'C'. lv_lado = 'Compra'. ELSE. lv_lado = 'Venta'. ENDIF.
    WRITE gs_lin-fecha TO lv_f DD/MM/YYYY.
    WRITE gs_lin-nro TO lv_nro LEFT-JUSTIFIED.
    WRITE: / lv_nro, 5 lv_fte, 15 lv_lado, 22 gs_lin-kurst, 28 lv_f.
    lv_r2 = gs_lin-anterior.
    WRITE AT 40(16) lv_r2.
    lv_r2 = gs_lin-nuevo.
    WRITE AT 58(16) lv_r2.
    IF gs_lin-type CA 'EA'.
      FORMAT COLOR COL_NEGATIVE.
    ELSEIF gs_lin-type = 'W'.
      FORMAT COLOR COL_TOTAL.
    ELSE.
      FORMAT COLOR COL_POSITIVE.
    ENDIF.
    WRITE AT 76 gs_lin-message.
    FORMAT COLOR OFF.
    IF sy-batch = abap_true.
      MESSAGE s398(00) WITH gs_lin-kurst gs_lin-message '' ''.
    ENDIF.
  ENDLOOP.
  ULINE.
  IF gv_error = abap_true.
    WRITE / 'Hubo errores: no se grabo ningun tipo de cambio.'.
  ENDIF.
ENDFORM.

*----------------------------------------------------------------------*
* Lectura BNA (FORMs bna_url, bna_http, bna_parse, bna_leer_fuente)
*----------------------------------------------------------------------*
INCLUDE zfin_bna_leer.
