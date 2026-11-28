# SAP FX BNA — Cotizaciones del Banco Nación para SAP ECC

Programas ABAP Z para SAP ECC 6.0 que actualizan los tipos de cambio USD/ARS en
`TCURR` con la cotización publicada por el **Banco de la Nación Argentina**
(dólar **divisa** o **billete**), usando la BAPI estándar
`BAPI_EXCHANGERATE_CREATE` (no escribe directo en tablas).

Compatible con SAP NetWeaver 7.31 (ECC 6.0 EHP6). Sin sintaxis 7.40+.

## Objetos

| Objeto | Tipo | Descripción |
|---|---|---|
| `ZFIN_TC_BNA` | Programa ejecutable | Carga automática desde el BNA. Sin popups, apto para job (SM36). Modo test. |
| `ZFIN_TC_BNA3` | Programa ejecutable | Carga de hasta 3 tipos de cambio en una corrida (fuente y valor por línea). Apto para job. |
| `ZFIN_TC` | Programa ejecutable | Carga manual. Propone los valores del BNA y permite corregirlos antes de grabar. |
| `ZFIN_BNA_LEER` | Include | Lectura HTTPS y parseo de las páginas del BNA (Divisa, Billete, Histórico). Usado por los programas. |

## Fuentes de datos

| Opción | Página | Ejemplo |
|---|---|---|
| Divisa (por defecto) | https://www.bna.com.ar/Personas, tabla "Cotización Divisas" | `1605.0000` |
| Billete (check "Usar dólar BILLETE") | https://www.bna.com.ar/Personas, tabla "Cotización Billetes" | `1625,00` |
| Divisa histórico (opcional, check "Divisa desde MonedasHistorico") | https://www.bna.com.ar/Cotizador/MonedasHistorico | `1605.0000` |

La fecha de validez que se graba es la fecha de cotización publicada por el BNA
en la tabla leída. El histórico es solo para divisa: no se puede combinar con
billete.

## Uso

- La **compra** se graba en "Tipo de cambio compra" (por defecto `G`) y la
  **venta** en "Tipo de cambio venta" (por defecto `B`).
- Checks **Grabar COMPRA** / **Grabar VENTA**: permiten grabar uno solo; el otro
  tipo no se toca.
- Los tipos destino son editables. Para actualizar varios tipos con distintas
  combinaciones, una corrida por combinación (variantes o pasos de un job).

Ejemplo con tres tipos:

| Corrida | Billete | Compra → | Venta → |
|---|---|---|---|
| 1 | no | `G` | `B` |
| 2 | sí | — | `M` |

### Varios tipos en una corrida (ZFIN_TC_BNA3)

Hasta 3 líneas; cada línea activa graba un tipo de cambio con un valor del BNA:

| Línea | Fuente | Valor | Tipo (ejemplo) |
|---|---|---|---|
| 1 | Divisa | Compra | `ZDC` |
| 2 | Divisa | Venta | `ZDV` |
| 3 | Billete | Venta | `ZBV` |

- Fuentes por línea: Divisa, Billete o Divisa Histórico.
- Cada página del BNA se lee una sola vez por corrida (Divisa y Billete salen
  de la misma página Personas).
- Un mismo tipo no puede repetirse en dos líneas.
- Control de desvío por línea antes de grabar; si una línea falla, no se graba
  ninguna. Modo test disponible.

### Controles (ZFIN_TC_BNA)

- Compra y venta > 0 y venta ≥ compra.
- Desvío máximo contra el valor vigente (por defecto 20 %): si se supera, no graba.
- Si el valor vigente ya es igual, informa "Sin cambios".
- Si un tipo falla, no graba ninguno (rollback).

## Requisitos

1. **Salida HTTPS** desde el servidor de aplicación (ICM con CommonCryptoLib, TLS 1.2).
2. **STRUST** → PSE *SSL client Anonymous* (`ANONYM`) con la raíz de
   `www.bna.com.ar` importada. Hoy es **USERTrust RSA Certification Authority**
   (Sectigo), SHA-256
   `E7:93:C9:B0:2F:D8:AA:13:E2:1C:31:22:8A:CC:B0:81:19:64:3B:74:9C:89:89:64:B1:74:6D:46:C3:D4:CB:D2`.
3. Tipos de cambio definidos en **OB07** y factores USD/ARS en **OBBS** (`TCURF`).
   Si no hay factores, se usa 1:1.
4. Autorización `S_EXCHRATE`.

## Instalación

### Con abapGit (recomendado)

El repo está en formato [abapGit](https://abapgit.org) (lógica de carpetas
`PREFIX`, carpeta inicial `/src/`). Instala los programas, el include y las
transacciones `ZFIN_TC`, `ZFIN_TC_BNA` y `ZFIN_TC_BNA3`.

- **Online:** *New Online* → `https://github.com/dev-lang/sap-fx-bna.git`,
  elegir un paquete Z **dedicado** (por ejemplo `ZFIN_FX`) y hacer *Pull*.
  Usar un paquete solo para este repo: abapGit propone borrar los objetos del
  paquete que no estén en el repo.
- **Offline** (sin salida a GitHub desde SAP): descargar el ZIP del repo,
  *New Offline* → *Import zip* y luego *Pull*.

Después, activar los objetos si quedaron inactivos.

### Manual

1. SE38: crear el include `ZFIN_BNA_LEER` y los programas ejecutables `ZFIN_TC`,
   `ZFIN_TC_BNA` y `ZFIN_TC_BNA3` con el contenido de `src/*.prog.abap`. No
   requieren textos de selección.
2. SE93 (opcional): transacciones de reporte `ZFIN_TC`, `ZFIN_TC_BNA` y
   `ZFIN_TC_BNA3` (pantalla de selección 1000).

### Job diario (opcional)

SM36: job de `ZFIN_TC_BNA` con una variante, por ejemplo de lunes a viernes
después de las 17:00 (hora de actualización del BNA). Para varios tipos de
cambio, un paso por variante.

## Estructura

```
.abapgit.xml              configuración abapGit
src/package.devc.xml      paquete
src/zfin_tc.prog.*        ZFIN_TC (fuente + atributos)
src/zfin_tc_bna.prog.*    ZFIN_TC_BNA (fuente + atributos)
src/zfin_tc_bna3.prog.*   ZFIN_TC_BNA3 (fuente + atributos)
src/zfin_bna_leer.prog.*  include ZFIN_BNA_LEER
src/zfin_tc*.tran.xml     transacciones de reporte
```

## Aviso

Los programas leen el HTML público del BNA. Si la página cambia de formato, no
encuentran los valores y no graban nada. Proyecto personal, sin relación con el
Banco de la Nación Argentina.
