# src/catalogo.jl: modelos disponibles en la API
#
# Para añadir un modelo hacen falta un struct con sus métodos de `validar_modelo`, `solve_vfi`,
# `datos_respuesta` y `construir_grafico`, y una entrada en MODELOS. Las rutas y la página
# interactiva salen de aquí.

"Parámetro de un modelo. `limites` es lo que acepta la API; `rango` y `paso`, los del control web."
@with_kw struct Parametro
    id::Symbol
    nombre::String
    ayuda::String
    defecto::Float64
    rango::Tuple{Float64,Float64}
    paso::Float64
    limites::Tuple{Float64,Float64} = (-Inf, Inf)
    entero::Bool = false
end

struct Modelo
    id::String
    nombre::String
    descripcion::String
    parametros::Vector{Parametro}
    construir::Any # recibe los parámetros como argumentos con nombre
end

const P_BETA = Parametro(id=:beta, nombre="Paciencia (beta)", ayuda="Cuánto pesa el futuro en la decisión",
                         defecto=0.95, rango=(0, 0.99), paso=0.01)
const P_SUBSIDIO = Parametro(id=:c, nombre="Subsidio (c)", ayuda="Lo que se cobra en cada periodo sin empleo",
                             defecto=5, rango=(0, 120), paso=1)
# El límite de n evita que una sola petición acapare el servidor
const P_OFERTAS = Parametro(id=:n, nombre="Ofertas posibles (n)", ayuda="Salarios entre 10 y 100",
                            defecto=50, rango=(2, 500), paso=1, limites=(2, 5000), entero=true)

const MODELOS = [
    Modelo("mccall", "Búsqueda de empleo (McCall)",
           "¿Aceptar la oferta o seguir buscando? El empleo dura para siempre.",
           [P_BETA, P_SUBSIDIO, P_OFERTAS], JobSearchModel),
    Modelo("mccall_separation", "McCall con despidos",
           "¿Aceptar la oferta o seguir buscando, si el empleo se puede perder?",
           [P_BETA, P_SUBSIDIO,
            Parametro(id=:alpha, nombre="Despido (alpha)", ayuda="Probabilidad de perder el empleo en cada periodo",
                      defecto=0.1, rango=(0, 1), paso=0.01),
            P_OFERTAS], JobSearchModel),
    Modelo("growth", "Crecimiento óptimo",
           "¿Cuánto consumir hoy y cuánto invertir para mañana?",
           [Parametro(id=:alpha, nombre="Peso del capital (alpha)", ayuda="Cuánto aporta el capital a la producción",
                      defecto=0.36, rango=(0.1, 0.9), paso=0.01, limites=(0.1, 0.9)),
            Parametro(id=:beta, nombre="Paciencia (beta)", ayuda="Cuánto pesa el futuro en la decisión",
                      defecto=0.95, rango=(0.5, 0.99), paso=0.01, limites=(0.5, 0.99)),
            Parametro(id=:delta, nombre="Depreciación (delta)", ayuda="Parte del capital que se gasta en cada periodo",
                      defecto=0.1, rango=(0.01, 1), paso=0.01, limites=(0.01, 1)),
            Parametro(id=:n, nombre="Puntos del grid (n)", ayuda="Más puntos, más precisión",
                      defecto=200, rango=(10, 500), paso=10, limites=(10, 1000), entero=true)], GrowthModel)
]

buscar_modelo(id) = (i = findfirst(m -> m.id == id, MODELOS); isnothing(i) ? nothing : MODELOS[i])

"Descripción de un modelo para `GET /models`."
describir(m::Modelo) = Dict(
    "id" => m.id,
    "name" => m.nombre,
    "description" => m.descripcion,
    "parameters" => [Dict(
        "id" => p.id, "name" => p.nombre, "help" => p.ayuda, "integer" => p.entero,
        "default" => p.defecto, "suggested_range" => p.rango, "step" => p.paso
    ) for p in m.parametros]
)
