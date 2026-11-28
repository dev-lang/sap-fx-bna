*&---------------------------------------------------------------------*
*& Include ZFIN_BNA_LEER
*&---------------------------------------------------------------------*
*& Lectura de la cotizacion del dolar del Banco de la Nacion Argentina
*& (BNA) via HTTPS. Usado por ZFIN_TC y ZFIN_TC_BNA.
*&
*&   - Divisa  (default): https://www.bna.com.ar/Cotizador/MonedasHistorico
*&                        (Cotizacion Divisas, ej. "1605.0000")
*&   - Billete (check)  : https://www.bna.com.ar/Personas, tabla Billetes
*&                        (ej. "1625,00")
*&   Devuelve fecha publicada, compra y venta (moneda local por 1 USD).
*&   No emite mensajes: ante un problema devuelve el texto en CV_ERROR.
*&
*& REQUISITOS
*&   - Salida HTTPS (ICM + CommonCryptoLib, TLS 1.2).
*&   - STRUST, PSE "SSL client Anonymous" (ANONYM) con la raiz de
*&     www.bna.com.ar (hoy USERTrust RSA Certification Authority).
*&   - Depende del HTML publico del BNA; si cambia, devuelve error.
*&   - Incluir AL FINAL del programa (solo contiene FORMs).
*&---------------------------------------------------------------------*
*&---------------------------------------------------------------------*
*& Lee fecha, compra y venta del dolar BNA (divisa o billete)
*&---------------------------------------------------------------------*
FORM bna_leer USING    iv_billete TYPE abap_bool
                       iv_ssl     TYPE ssfapplssl
              CHANGING cv_fecha   TYPE sy-datum
                       cv_compra  TYPE ukurs_curr
                       cv_venta   TYPE ukurs_curr
                       cv_error   TYPE string.
  CONSTANTS: lc_url_div TYPE string
               VALUE 'https://www.bna.com.ar/Cotizador/MonedasHistorico',
             lc_url_bil TYPE string
               VALUE 'https://www.bna.com.ar/Personas'.
  DATA: lv_url  TYPE string,
        lv_html TYPE string.

  CLEAR: cv_fecha, cv_compra, cv_venta, cv_error.
  IF iv_billete = abap_true.
    lv_url = lc_url_bil.
  ELSE.
    lv_url = lc_url_div.
  ENDIF.

  PERFORM bna_http USING lv_url iv_ssl CHANGING lv_html cv_error.
  CHECK cv_error IS INITIAL.
  PERFORM bna_parse USING lv_html iv_billete
                    CHANGING cv_fecha cv_compra cv_venta cv_error.
ENDFORM.

*&---------------------------------------------------------------------*
*& GET HTTPS con CL_HTTP_CLIENT
*&---------------------------------------------------------------------*
FORM bna_http USING    iv_url   TYPE string
                       iv_ssl   TYPE ssfapplssl
              CHANGING cv_html  TYPE string
                       cv_error TYPE string.
  DATA: lo_client TYPE REF TO if_http_client,
        lv_code   TYPE i,
        lv_codec  TYPE c LENGTH 10,
        lv_reason TYPE string,
        lv_msg    TYPE string.

  cl_http_client=>create_by_url(
    EXPORTING
      url                = iv_url
      ssl_id             = iv_ssl
    IMPORTING
      client             = lo_client
    EXCEPTIONS
      argument_not_found = 1
      plugin_not_active  = 2
      internal_error     = 3
      OTHERS             = 4 ).
  IF sy-subrc <> 0.
    cv_error = 'No se pudo crear el cliente HTTP (ver ICM/SSL)'.
    RETURN.
  ENDIF.

  lo_client->request->set_method( 'GET' ).
  lo_client->request->set_header_field(
    name  = 'User-Agent'
    value = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)' ).
  lo_client->propertytype_accept_cookie = if_http_client=>co_enabled.

  lo_client->send(
    EXCEPTIONS
      http_communication_failure = 1
      http_invalid_state         = 2
      http_processing_failed     = 3
      OTHERS                     = 4 ).
  IF sy-subrc = 0.
    lo_client->receive(
      EXCEPTIONS
        http_communication_failure = 1
        http_invalid_state         = 2
        http_processing_failed     = 3
        OTHERS                     = 4 ).
  ENDIF.
  IF sy-subrc <> 0.
    lo_client->get_last_error( IMPORTING message = lv_msg ).
    lo_client->close( ).
    CONCATENATE 'Error HTTP BNA:' lv_msg INTO cv_error SEPARATED BY space.
    RETURN.
  ENDIF.

  lo_client->response->get_status( IMPORTING code   = lv_code
                                             reason = lv_reason ).
  cv_html = lo_client->response->get_cdata( ).
  lo_client->close( ).

  IF lv_code <> 200.
    lv_codec = lv_code.
    CONDENSE lv_codec.
    CONCATENATE 'BNA respondio HTTP' lv_codec lv_reason
                INTO cv_error SEPARATED BY space.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*& Extrae fecha y fila "Dolar U.S.A" (compra / venta)
*&---------------------------------------------------------------------*
FORM bna_parse USING    iv_html    TYPE string
                        iv_billete TYPE abap_bool
               CHANGING cv_fecha   TYPE sy-datum
                        cv_compra  TYPE ukurs_curr
                        cv_venta   TYPE ukurs_curr
                        cv_error   TYPE string.
  DATA: lv_off  TYPE i,
        lv_part TYPE string,
        lv_dd   TYPE string,
        lv_mm   TYPE string,
        lv_yyyy TYPE string,
        lv_c    TYPE string,
        lv_v    TYPE string.

  lv_part = iv_html.
* Billetes: se posiciona en la seccion "billetes" de la pagina Personas
  IF iv_billete = abap_true.
    FIND 'id="billetes"' IN iv_html MATCH OFFSET lv_off.
    IF sy-subrc = 0.
      lv_part = iv_html+lv_off.
    ENDIF.
  ENDIF.

* Fecha publicada (dd/mm/aaaa)
  FIND FIRST OCCURRENCE OF REGEX '(\d{1,2})/(\d{1,2})/(\d{4})'
    IN lv_part SUBMATCHES lv_dd lv_mm lv_yyyy.
  IF sy-subrc <> 0.
    cv_error = 'No se encontro la fecha de cotizacion en la pagina BNA'.
    RETURN.
  ENDIF.
  IF strlen( lv_dd ) = 1. CONCATENATE '0' lv_dd INTO lv_dd. ENDIF.
  IF strlen( lv_mm ) = 1. CONCATENATE '0' lv_mm INTO lv_mm. ENDIF.
  CONCATENATE lv_yyyy lv_mm lv_dd INTO cv_fecha.

* Fila "Dolar U.S.A": las dos celdas numericas siguientes
  FIND 'Dolar U.S.A' IN lv_part MATCH OFFSET lv_off.
  IF sy-subrc <> 0.
    cv_error = 'No se encontro la fila Dolar U.S.A en la pagina BNA'.
    RETURN.
  ENDIF.
  lv_part = lv_part+lv_off.
  FIND FIRST OCCURRENCE OF REGEX
    '<td[^>]*>\s*([0-9.,]+)\s*</td>\s*<td[^>]*>\s*([0-9.,]+)\s*</td>'
    IN lv_part SUBMATCHES lv_c lv_v.
  IF sy-subrc <> 0.
    cv_error = 'No se pudieron leer compra/venta del Dolar U.S.A'.
    RETURN.
  ENDIF.

  PERFORM bna_numero USING lv_c CHANGING cv_compra cv_error.
  CHECK cv_error IS INITIAL.
  PERFORM bna_numero USING lv_v CHANGING cv_venta cv_error.
  CHECK cv_error IS INITIAL.

  IF cv_compra <= 0 OR cv_venta <= 0 OR cv_venta < cv_compra.
    cv_error = 'Valores leidos del BNA no validos (compra/venta)'.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*& "1.625,00" / "1625,00" / "1605.0000" -> numero
*&---------------------------------------------------------------------*
FORM bna_numero USING    iv_txt   TYPE string
                CHANGING cv_rate  TYPE ukurs_curr
                         cv_error TYPE string.
  DATA lv_txt TYPE string.
  lv_txt = iv_txt.
  IF lv_txt CS ','.
    REPLACE ALL OCCURRENCES OF '.' IN lv_txt WITH ''.
    REPLACE ALL OCCURRENCES OF ',' IN lv_txt WITH '.'.
  ENDIF.
  CONDENSE lv_txt NO-GAPS.
  TRY.
      cv_rate = lv_txt.
    CATCH cx_sy_conversion_error.
      CONCATENATE 'Valor no numerico en la pagina BNA:' iv_txt
                  INTO cv_error SEPARATED BY space.
  ENDTRY.
ENDFORM.
