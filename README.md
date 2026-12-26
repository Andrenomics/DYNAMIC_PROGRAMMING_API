# API de Programación Dinámica

API HTTP en Julia que resuelve modelos económicos de programación dinámica mediante iteración de la función de valor (VFI) y devuelve los resultados como JSON o como gráfico.

![Función de valor y salario de reserva con beta=0.9 y c=20](docs/ejemplo.png)

## Modelos

### Búsqueda de empleo de McCall (`mccall`)

En cada periodo, una persona desempleada recibe una oferta salarial `w` y decide si la acepta para siempre o si cobra el subsidio `c` y espera otra oferta:

$$v(w) = \max\left\{ \frac{w}{1-\beta},\; c + \beta \sum_{w'} v(w')\,\phi(w') \right\}$$

El **salario de reserva** `w*` es la menor oferta que conviene aceptar. Las ofertas van de 10 a 100, repartidas en `n` puntos con la misma probabilidad.

### McCall con despidos (`mccall_separation`)

Igual que el anterior, pero el empleo se pierde en cada periodo con probabilidad `alpha`. El valor de aceptar pasa a ser:

$$v_e(w) = w + \beta\left[(1-\alpha)\,v_e(w) + \alpha \sum_{w'} v(w')\,\phi(w')\right]$$

### Crecimiento óptimo (`growth`)

Una economía produce `k^alpha` y decide cuánto consumir y cuánto capital `k'` dejar para mañana. El capital se deprecia a una tasa `delta`:

$$v(k) = \max_{k'} \left\{ \ln\left(k^\alpha + (1-\delta)k - k'\right) + \beta\, v(k') \right\}$$

Con `delta = 1` la solución exacta es `k' = alpha * beta * k^alpha`, y los tests comparan el resultado con ella.

## Instalación

Necesitas [Julia](https://julialang.org/downloads/). El proyecto se ha probado con la versión 1.13.

```shell
git clone https://github.com/Andrenomics/DYNAMIC_PROGRAMMING_API.git
cd DYNAMIC_PROGRAMMING_API
julia --project=. -e "using Pkg; Pkg.instantiate()"
```

## Uso

```shell
julia main.jl
```

El servidor queda en `http://127.0.0.1:8080`. Ábrelo en el navegador para usar la página interactiva, con controles para cada parámetro.

También puedes pedir un gráfico directamente:

<http://127.0.0.1:8080/models/growth/plot?alpha=0.4&delta=0.2>

### Rutas

| Método | Ruta | Devuelve |
|---|---|---|
| GET | `/` | Página interactiva |
| GET | `/health` | Texto que confirma que la API está activa |
| GET | `/models` | Lista de modelos con sus parámetros |
| POST | `/models/{id}/solve` | Solución completa en JSON |
| GET, POST | `/models/{id}/plot` | Gráfico en PNG o SVG |
| POST | `/solve` | Igual que `/models/mccall/solve` |
| GET, POST | `/plot` | Igual que `/models/mccall/plot` |
| POST | `/solve_and_save` | Guarda la solución de McCall en `resultado_modelo_dp.csv`, en el servidor, y sobrescribe el anterior |

### Parámetros

Todos son opcionales. En GET van en la URL; en POST, en un cuerpo JSON.

| Modelo | Parámetro | Por defecto | Descripción |
|---|---|---|---|
| `mccall`, `mccall_separation` | `beta` | 0.95 | Factor de descuento, `0 <= beta < 1` |
| | `c` | 5 | Subsidio de desempleo por periodo |
| | `n` | 50 | Número de ofertas posibles, entero de 2 a 5000 |
| Solo `mccall_separation` | `alpha` | 0.1 | Probabilidad de perder el empleo, de 0 a 1 |
| `growth` | `alpha` | 0.36 | Peso del capital en la producción, de 0.1 a 0.9 |
| | `beta` | 0.95 | Factor de descuento, de 0.5 a 0.99 |
| | `delta` | 0.1 | Depreciación del capital, de 0.01 a 1 |
| | `n` | 200 | Puntos del grid de capital, entero de 10 a 1000 |

Las rutas `plot` aceptan además `format`: `png` (por defecto) o `svg`.

### Ejemplos

JavaScript:

```js
const r = await fetch("http://127.0.0.1:8080/models/mccall/solve", {
  method: "POST",
  body: JSON.stringify({ beta: 0.9, c: 5, n: 4 })
});
const datos = await r.json();
```

PowerShell:

```powershell
Invoke-RestMethod -Method Post -Uri http://127.0.0.1:8080/models/mccall/solve -Body '{"beta":0.9,"c":5,"n":4}'
```

Respuesta (números redondeados):

```json
{
  "status": "success",
  "model": "mccall",
  "summary": "Acepta cualquier oferta de 100.0 o más; si es menor, sigue buscando.",
  "parameters": { "beta": 0.9, "c": 5.0, "n": 4 },
  "reservation_wage": 100.0,
  "iterations": 46,
  "converged": true,
  "w_grid": [10.0, 40.0, 70.0, 100.0],
  "value_function": [707.69, 707.69, 707.69, 1000.0],
  "sample_value_function": [707.69, 707.69, 707.69, 1000.0]
}
```

- `summary` explica el resultado en una frase.
- `reservation_wage` es `null` si no conviene aceptar ninguna oferta.
- `converged` es `false` si se agotaron las iteraciones antes de alcanzar la tolerancia.
- `sample_value_function` contiene los primeros 5 valores de `value_function`.
- `growth` devuelve `k_grid`, `policy` (el capital `k'` elegido en cada punto), `consumption` y `steady_state` en lugar de los campos de salarios.

Los errores tienen la forma `{"status": "error", "message": "..."}`, con código 400 si los parámetros no son válidos y 404 si el modelo no existe.

## Configuración

Se cambia con variables de entorno:

| Variable | Por defecto | Descripción |
|---|---|---|
| `HOST` | `127.0.0.1` | Dirección en la que escucha |
| `PORT` | `8080` | Puerto |
| `CORS_ORIGIN` | `*` | Origen web autorizado a llamar a la API |

La API no incluye autenticación. Añádela y limita `CORS_ORIGIN` antes de exponerla en internet.

## Añadir un modelo

Crea un archivo en `src/models/` con un struct y sus métodos de `validar_modelo`, `solve_vfi`, `datos_respuesta` y `construir_grafico`, inclúyelo en `src/DynamicProgrammingAPI.jl` y añade una entrada en `src/catalogo.jl`. Las rutas y la página interactiva lo recogen solas.

## Tests

```shell
julia test/runtests.jl
```

## Licencia

[MIT](LICENSE)
