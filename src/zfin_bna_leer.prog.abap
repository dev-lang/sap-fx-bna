*&---------------------------------------------------------------------*
*& Include ZFIN_BNA_LEER
*&---------------------------------------------------------------------*
*& Lectura de la cotizacion del dolar del Banco de la Nacion Argentina
*& (BNA) via HTTPS. Usado por ZFIN_TC, ZFIN_TC_BNA y ZFIN_TC_BNA3.
*&
*&   Fuentes (IV_FUENTE):
*&   - D Divisa  (default): https://www.bna.com.ar/Personas,
*&                tabla "Cotizacion Divisas" (ej. "1605.0000")
*&   - B Billete          : https://www.bna.com.ar/Personas,
*&                tabla "Cotizacion Billetes" (ej. "1625,00")
*&   - H Divisa historico (opcional):
*&                https://www.bna.com.ar/Cotizador/MonedasHistorico
*&   Devuelve fecha publicada, compra y venta (moneda local por 1 USD).
*&   No emite mensajes: ante un problema devuelve el texto en CV_ERROR.
*&
*&   FORMs:
*&   - BNA_LEER_FUENTE: lee una fuente (D, B o H).
*&   - BNA_LEER       : compatibilidad (billete X/espacio -> B/D).
*&   - BNA_URL + BNA_HTTP + BNA_PARSE: para leer la pagina una sola vez
*&     y extraer varias tablas (D y B comparten la pagina Personas).
*&
*& REQUISITOS
*&   - Salida HTTPS (ICM + CommonCryptoLib, TLS 1.2).
*&   - STRUST, PSE "SSL client Anonymous" (ANONYM) con la raiz de
*&     www.bna.com.ar (hoy USERTrust RSA Certification Authority).
*&   - Depende del HTML publico del BNA; si cambia, devuelve error.
*&   - Incluir AL FINAL del programa (solo contiene FORMs).
*&---------------------------------------------------------------------*
*&---------------------------------------------------------------------*
*& Lee fecha, compra y venta del dolar BNA de una fuente (D / B / H)
*&---------------------------------------------------------------------*
FORM bna_leer_fuente USING    iv_fuente TYPE c
                              iv_ssl    TYPE ssfapplssl
                     CHANGING cv_fecha  TYPE sy-datum
                              cv_compra TYPE ukurs_curr
                              cv_venta  TYPE ukurs_curr
                              cv_error  TYPE string.
  DATA: lv_url  TYPE string,
        lv_html TYPE string.

  CLEAR: cv_fecha, cv_compra, cv_venta, cv_error.
  PERFORM bna_url USING iv_fuente CHANGING lv_url cv_error.
  CHECK cv_error IS INITIAL.
  PERFORM bna_http USING lv_url iv_ssl CHANGING lv_html cv_error.
  CHECK cv_error IS INITIAL.
  PERFORM bna_parse USING lv_html iv_fuente
                    CHANGING cv_fecha cv_compra cv_venta cv_error.
ENDFORM.

*&---------------------------------------------------------------------*
*& Compatibilidad: billete = X -> tabla Billetes, si no tabla Divisas
*& (ambas de la pagina Personas)
*&---------------------------------------------------------------------*
FORM bna_leer USING    iv_billete TYPE abap_bool
                       iv_ssl     TYPE ssfapplssl
              CHANGING cv_fecha   TYPE sy-datum
                       cv_compra  TYPE ukurs_curr
                       cv_venta   TYPE ukurs_curr
                       cv_error   TYPE string.
  DATA lv_fuente TYPE c LENGTH 1.
  IF iv_billete = abap_true.
    lv_fuente = 'B'.
  ELSE.
    lv_fuente = 'D'.
  ENDIF.
  PERFORM bna_leer_fuente USING lv_fuente iv_ssl
                          CHANGING cv_fecha cv_compra cv_venta cv_error.
ENDFORM.

*&---------------------------------------------------------------------*
*& URL de cada fuente
*&---------------------------------------------------------------------*
FORM bna_url USING    iv_fuente TYPE c
             CHANGING cv_url    TYPE string
                      cv_error  TYPE string.
  CONSTANTS: lc_url_per TYPE string
               VALUE 'https://www.bna.com.ar/Personas',
             lc_url_his TYPE string
               VALUE 'https://www.bna.com.ar/Cotizador/MonedasHistorico'.
  CLEAR cv_url.
  CASE iv_fuente.
    WHEN 'D' OR 'B'.
      cv_url = lc_url_per.
    WHEN 'H'.
      cv_url = lc_url_his.
    WHEN OTHERS.
      CONCATENATE 'Fuente BNA no valida:' iv_fuente
                  INTO cv_error SEPARATED BY space.
  ENDCASE.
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
*& Extrae fecha y fila "Dolar U.S.A" (compra / venta) de la fuente
*&   D: tabla id="divisas"  /  B: tabla id="billetes"  (pagina Personas)
*&   H: pagina MonedasHistorico completa
*&---------------------------------------------------------------------*
FORM bna_parse USING    iv_html   TYPE string
                        iv_fuente TYPE c
               CHANGING cv_fecha  TYPE sy-datum
                        cv_compra TYPE ukurs_curr
                        cv_venta  TYPE ukurs_curr
                        cv_error  TYPE string.
  DATA: lv_off  TYPE i,
        lv_sec  TYPE string,
        lv_tab  TYPE string,
        lv_part TYPE string,
        lv_dd   TYPE string,
        lv_mm   TYPE string,
        lv_yyyy TYPE string,
        lv_c    TYPE string,
        lv_v    TYPE string.

  CLEAR: cv_fecha, cv_compra, cv_venta, cv_error.
  lv_part = iv_html.

* Personas: se posiciona en la tabla de la fuente y corta en </table>
  CASE iv_fuente.
    WHEN 'D'.
      lv_sec = 'id="divisas"'.
      lv_tab = 'Cotizacion Divisas'.
    WHEN 'B'.
      lv_sec = 'id="billetes"'.
      lv_tab = 'Cotizacion Billetes'.
  ENDCASE.
  IF lv_sec IS NOT INITIAL.
    FIND lv_sec IN iv_html MATCH OFFSET lv_off.
    IF sy-subrc <> 0.
      CONCATENATE 'No se encontro la tabla' lv_tab 'en la pagina BNA'
                  INTO cv_error SEPARATED BY space.
      RETURN.
    ENDIF.
    lv_part = iv_html+lv_off.
    FIND '</table>' IN lv_part MATCH OFFSET lv_off.
    IF sy-subrc = 0.
      lv_part = lv_part(lv_off).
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
