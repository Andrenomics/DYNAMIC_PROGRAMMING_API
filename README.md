# API de Programación Dinámica

API HTTP en Julia que resuelve el modelo de búsqueda de empleo de McCall mediante iteración de la función de valor (VFI) y devuelve los resultados como JSON o como gráfico.

![Función de valor y salario de reserva con beta=0.9 y c=20](docs/ejemplo.png)

## El modelo

En cada periodo, una persona desempleada recibe una oferta salarial `w` y decide si la acepta para siempre o si cobra el subsidio `c` y espera otra oferta:

$$v(w) = \max\left\{ \frac{w}{1-\beta},\; c + \beta \sum_{w'} v(w')\,\phi(w') \right\}$$

El **salario de reserva** `w*` es la menor oferta que conviene aceptar. Las ofertas van de 10 a 100, repartidas en `n` puntos con la misma probabilidad.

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

<http://127.0.0.1:8080/plot?beta=0.9&c=20&n=100>

### Rutas

| Método | Ruta | Devuelve |
|---|---|---|
| GET | `/` | Página interactiva |
| GET | `/health` | Texto que confirma que la API está activa |
| POST | `/solve` | Solución completa en JSON |
| GET, POST | `/plot` | Gráfico en PNG o SVG |
| POST | `/solve_and_save` | Guarda la solución en `resultado_modelo_dp.csv`, en el servidor, y sobrescribe el anterior |

### Parámetros

Todos son opcionales. En GET van en la URL; en POST, en un cuerpo JSON.

| Parámetro | Por defecto | Descripción |
|---|---|---|
| `beta` | 0.95 | Factor de descuento, `0 <= beta < 1` |
| `c` | 5 | Subsidio de desempleo por periodo |
| `n` | 50 | Número de ofertas posibles, entero de 2 a 5000 |
| `format` | `png` | Solo en `/plot`: `png` o `svg` |

### Ejemplos

JavaScript:

```js
const r = await fetch("http://127.0.0.1:8080/solve", {
  method: "POST",
  body: JSON.stringify({ beta: 0.9, c: 5, n: 4 })
});
const datos = await r.json();
```

PowerShell:

```powershell
Invoke-RestMethod -Method Post -Uri http://127.0.0.1:8080/solve -Body '{"beta":0.9,"c":5,"n":4}'
```

Respuesta (números redondeados):

```json
{
  "status": "success",
  "parameters": { "beta": 0.9, "c": 5.0, "n": 4 },
  "reservation_wage": 100.0,
  "iterations": 46,
  "converged": true,
  "w_grid": [10.0, 40.0, 70.0, 100.0],
  "value_function": [707.69, 707.69, 707.69, 1000.0],
  "sample_value_function": [707.69, 707.69, 707.69, 1000.0]
}
```

- `reservation_wage` es `null` si no conviene aceptar ninguna oferta.
- `converged` es `false` si se agotaron las iteraciones antes de alcanzar la tolerancia.
- `sample_value_function` contiene los primeros 5 valores de `value_function`.

Los errores tienen la forma `{"status": "error", "message": "..."}`, con código 400 si los parámetros no son válidos.

## Configuración

Se cambia con variables de entorno:

| Variable | Por defecto | Descripción |
|---|---|---|
| `HOST` | `127.0.0.1` | Dirección en la que escucha |
| `PORT` | `8080` | Puerto |
| `CORS_ORIGIN` | `*` | Origen web autorizado a llamar a la API |

La API no incluye autenticación. Añádela y limita `CORS_ORIGIN` antes de exponerla en internet.

## Tests

```shell
julia test/runtests.jl
```

## Licencia

[MIT](LICENSE)
