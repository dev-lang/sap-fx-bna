*&---------------------------------------------------------------------*
*& Report ZFIN_TC
*&---------------------------------------------------------------------*
*& Actualizacion manual de tipos de cambio compra/venta (G y B)
*&
*& DESCRIPCION
*&   Pantalla para cargar la cotizacion de compra y venta de una moneda
*&   extranjera a una fecha de validez. Graba en TCURR usando la BAPI
*&   estandar BAPI_EXCHANGERATE_CREATE (no escribe directo en tablas).
*&   Si ya existe cotizacion para esa fecha, la actualiza.
*&     - Tipo compra (default G) = valor de compra
*&     - Tipo venta  (default B) = valor de venta
*&   Al iniciar propone fecha, compra y venta leidas del Banco Nacion:
*&     - Sin tildar        : dolar DIVISA  (Personas, "Cotizacion Divisas")
*&     - Billete           : dolar BILLETE (Personas, "Cotizacion Billetes")
*&     - Historico (opcion): DIVISA desde Cotizador/MonedasHistorico
*&   Al tildar/destildar un check vuelve a proponer. Si el BNA no
*&   responde, propone los valores vigentes en SAP. Los valores se
*&   pueden corregir a mano antes de grabar.
*&   Checks "Grabar COMPRA" / "Grabar VENTA" (tildados por defecto):
*&   permiten grabar solo uno de los dos tipos; el otro no se toca.
*&   Los tipos destino son editables (ej. M): para N tipos, una corrida
*&   por combinacion. Ayuda breve visible en la pantalla de seleccion.
*&   Pide confirmacion antes de grabar y muestra un log con el valor
*&   anterior y el nuevo. Si algun tipo falla, no graba ninguno.
*&   Si se graban ambas, tipo compra y tipo venta deben ser distintos.
*&   La lectura del BNA esta en el include ZFIN_BNA_LEER.
*&
*& COMPATIBILIDAD
*&   SAP ECC 6.0 (probado en EHP6, SAP_BASIS 731). Sin sintaxis 7.40+.
*&
*& REQUISITOS / DEPENDENCIAS
*&   1. Include ZFIN_BNA_LEER (y sus requisitos HTTPS/STRUST para la
*&      propuesta automatica; sin eso igual funciona en modo manual).
*&   2. Tipos de cambio G y B definidos (OB07) y factores en TCURF
*&      (OBBS). Si no existen se usa 1:1.
*&   3. Cotizacion directa (moneda local por 1 unidad de la extranjera).
*&   4. Autorizacion S_EXCHRATE.
*&
*& INSTALACION MANUAL (si no se usa abapGit)
*&   1. SE38: crear el include ZFIN_BNA_LEER y el programa ejecutable
*&      ZFIN_TC. No requiere textos de seleccion (COMMENT).
*&   2. SE93 (opcional): transaccion de reporte ZFIN_TC.
*&---------------------------------------------------------------------*
REPORT zfin_tc LINE-SIZE 200.


TYPES: BEGIN OF ty_log,
         kurst    TYPE kurst_curr,
         anterior TYPE ukurs_curr,
         nuevo    TYPE ukurs_curr,
         type     TYPE bapi_mtype,
         message  TYPE bapi_msg,
       END OF ty_log.

DATA: gt_log    TYPE STANDARD TABLE OF ty_log,
      gs_log    TYPE ty_log,
      gv_error  TYPE abap_bool,
      gv_cancel TYPE abap_bool.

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
PARAMETERS p_bill AS CHECKBOX DEFAULT space USER-COMMAND bill.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN BEGIN OF LINE.
SELECTION-SCREEN COMMENT 1(31) c_hist FOR FIELD p_hist.
SELECTION-SCREEN POSITION 33.
PARAMETERS p_hist AS CHECKBOX DEFAULT space USER-COMMAND hist.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN BEGIN OF LINE.
SELECTION-SCREEN COMMENT 1(31) c_fec FOR FIELD p_fecha.
SELECTION-SCREEN POSITION 33.
PARAMETERS p_fecha TYPE sy-datum DEFAULT sy-datum OBLIGATORY.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN BEGIN OF LINE.
SELECTION-SCREEN COMMENT 1(31) c_com FOR FIELD p_compra.
SELECTION-SCREEN POSITION 33.
PARAMETERS p_compra TYPE ukurs_curr.
SELECTION-SCREEN END OF LINE.
SELECTION-SCREEN BEGIN OF LINE.
SELECTION-SCREEN COMMENT 1(31) c_ven FOR FIELD p_venta.
SELECTION-SCREEN POSITION 33.
PARAMETERS p_venta TYPE ukurs_curr.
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
SELECTION-SCREEN END OF BLOCK b1.

SELECTION-SCREEN BEGIN OF BLOCK b2 WITH FRAME.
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
  c_h3 = 'Varios tipos: una corrida por combinacion (guarde cada una como variante).'.
  c_bill = 'Usar dolar BILLETE (no divisa)'.
  c_hist = 'Divisa desde MonedasHistorico'.
  c_fec  = 'Fecha de validez'.
  c_com  = 'Cotizacion COMPRA'.
  c_ven  = 'Cotizacion VENTA'.
  c_gc   = 'Grabar COMPRA (tipo compra)'.
  c_gv   = 'Grabar VENTA (tipo venta)'.
  c_kc   = 'Tipo de cambio compra'.
  c_kv   = 'Tipo de cambio venta'.
  c_fcur = 'Moneda extranjera'.
  c_tcur = 'Moneda local'.
  PERFORM proponer.

*----------------------------------------------------------------------*
AT SELECTION-SCREEN.
  IF p_bill = abap_true AND p_hist = abap_true.
    MESSAGE 'MonedasHistorico es solo para divisa: destilde BILLETE' TYPE 'E'.
  ENDIF.
  IF sy-ucomm = 'BILL' OR sy-ucomm = 'HIST'.
    PERFORM proponer.
    RETURN.
  ENDIF.
  CHECK sy-ucomm = 'ONLI'.
  IF p_gc = abap_false AND p_gv = abap_false.
    MESSAGE 'Marcar al menos una cotizacion a grabar' TYPE 'E'.
  ENDIF.
  IF p_gc = abap_true AND p_gv = abap_true AND p_kc = p_kv.
    MESSAGE 'Tipo compra y venta iguales: la venta pisaria a la compra' TYPE 'E'.
  ENDIF.
  IF p_gc = abap_true AND p_compra <= 0.
    MESSAGE 'La cotizacion de compra debe ser mayor a cero' TYPE 'E'.
  ENDIF.
  IF p_gv = abap_true AND p_venta <= 0.
    MESSAGE 'La cotizacion de venta debe ser mayor a cero' TYPE 'E'.
  ENDIF.
  IF p_gc = abap_true AND p_gv = abap_true AND p_venta < p_compra.
    MESSAGE 'Atencion: la venta es menor que la compra' TYPE 'W'.
  ENDIF.

*----------------------------------------------------------------------*
START-OF-SELECTION.
  PERFORM confirmar.
  IF gv_cancel = abap_true.
    MESSAGE 'Operacion cancelada, no se grabo nada' TYPE 'S'.
    RETURN.
  ENDIF.
  IF p_gc = abap_true.
    PERFORM grabar USING p_kc p_compra.
  ENDIF.
  IF p_gv = abap_true.
    PERFORM grabar USING p_kv p_venta.
  ENDIF.
  PERFORM commit_o_rollback.
  PERFORM mostrar_log.

*&---------------------------------------------------------------------*
*& Propone fecha/compra/venta desde BNA (o vigentes en SAP si falla)
*&---------------------------------------------------------------------*
FORM proponer.
  DATA: lv_fecha TYPE sy-datum,
        lv_c     TYPE ukurs_curr,
        lv_v     TYPE ukurs_curr,
        lv_err   TYPE string,
        lv_f     TYPE c LENGTH 10,
        lv_tipo  TYPE c LENGTH 18,
        lv_fuente TYPE c LENGTH 1,
        lv_ssl   TYPE ssfapplssl VALUE 'ANONYM'.

  IF p_bill = abap_true.
    lv_fuente = 'B'.
    lv_tipo   = 'billete'.
  ELSEIF p_hist = abap_true.
    lv_fuente = 'H'.
    lv_tipo   = 'divisa (historico)'.
  ELSE.
    lv_fuente = 'D'.
    lv_tipo   = 'divisa'.
  ENDIF.
  PERFORM bna_leer_fuente USING lv_fuente lv_ssl
                          CHANGING lv_fecha lv_c lv_v lv_err.
  IF lv_err IS INITIAL.
    p_fecha  = lv_fecha.
    p_compra = lv_c.
    p_venta  = lv_v.
    WRITE lv_fecha TO lv_f DD/MM/YYYY.
    MESSAGE s398(00) WITH 'Propuesta BNA dolar' lv_tipo 'del' lv_f.
  ELSE.
    PERFORM leer_tc USING p_kc p_fecha CHANGING p_compra.
    PERFORM leer_tc USING p_kv p_fecha CHANGING p_venta.
    MESSAGE lv_err TYPE 'S' DISPLAY LIKE 'W'.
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
*& Popup de confirmacion
*&---------------------------------------------------------------------*
FORM confirmar.
  DATA: lv_q   TYPE c LENGTH 400,
        lv_f   TYPE c LENGTH 10,
        lv_c1  TYPE c LENGTH 20,
        lv_c2  TYPE c LENGTH 20,
        lv_r2  TYPE p LENGTH 15 DECIMALS 2,
        lv_ans TYPE c LENGTH 1.

  WRITE p_fecha TO lv_f DD/MM/YYYY.
  lv_r2 = p_compra.
  WRITE lv_r2 TO lv_c1 LEFT-JUSTIFIED.
  lv_r2 = p_venta.
  WRITE lv_r2 TO lv_c2 LEFT-JUSTIFIED.
  CONCATENATE 'Grabar' p_fcur '->' p_tcur 'valido desde' lv_f
              INTO lv_q SEPARATED BY space.
  IF p_gc = abap_true.
    CONCATENATE lv_q '- Compra (' p_kc '):' lv_c1
                INTO lv_q SEPARATED BY space.
  ENDIF.
  IF p_gv = abap_true.
    CONCATENATE lv_q '- Venta (' p_kv '):' lv_c2
                INTO lv_q SEPARATED BY space.
  ENDIF.
  CONCATENATE lv_q '?' INTO lv_q SEPARATED BY space.

  CALL FUNCTION 'POPUP_TO_CONFIRM'
    EXPORTING
      titlebar              = 'Actualizar tipos de cambio'
      text_question         = lv_q
      text_button_1         = 'Grabar'
      text_button_2         = 'Cancelar'
      display_cancel_button = space
    IMPORTING
      answer                = lv_ans
    EXCEPTIONS
      OTHERS                = 1.
  IF sy-subrc <> 0 OR lv_ans <> '1'.
    gv_cancel = abap_true.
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
  PERFORM leer_tc USING iv_kurst p_fecha CHANGING gs_log-anterior.

* Factores vigentes de TCURF (lectura); si no hay, 1:1
  CONVERT DATE p_fecha INTO INVERTED-DATE lv_gdatu.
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
  ls_rate-valid_from = p_fecha.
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
  ENDIF.
  APPEND gs_log TO gt_log.
ENDFORM.

*&---------------------------------------------------------------------*
FORM commit_o_rollback.
  IF gv_error = abap_true.
    CALL FUNCTION 'BAPI_TRANSACTION_ROLLBACK'.
  ELSE.
    CALL FUNCTION 'BAPI_TRANSACTION_COMMIT'
      EXPORTING
        wait = abap_true.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
FORM mostrar_log.
  DATA: lv_f  TYPE c LENGTH 10,
        lv_r2 TYPE p LENGTH 15 DECIMALS 2.

  WRITE p_fecha TO lv_f DD/MM/YYYY.
  FORMAT INTENSIFIED ON.
  WRITE: / 'Tipos de cambio', p_fcur, '->', p_tcur,
           '- valido desde', lv_f.
  FORMAT INTENSIFIED OFF.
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
    ELSE.
      FORMAT COLOR COL_POSITIVE.
    ENDIF.
    WRITE AT 48 gs_log-message.
    FORMAT COLOR OFF.
  ENDLOOP.
  ULINE.
  IF gv_error = abap_true.
    WRITE / 'Hubo errores: no se grabo ningun tipo de cambio.'.
  ELSE.
    WRITE / 'Tipos de cambio grabados correctamente.'.
  ENDIF.
ENDFORM.

*----------------------------------------------------------------------*
* Lectura BNA (FORM bna_leer_fuente)
*----------------------------------------------------------------------*
INCLUDE zfin_bna_leer.
