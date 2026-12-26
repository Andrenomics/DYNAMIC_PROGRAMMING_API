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

parametro_beta(defecto) = Parametro(id=:beta, nombre="Paciencia (beta)", ayuda="Cuánto pesa el futuro en la decisión",
                                    defecto=defecto, rango=(0.5, 0.99), paso=0.01, limites=(0, 0.995))
# Los límites de nu y rho impiden que los precios y valores de mercado lleguen a ser negativos
parametro_rho(defecto, maximo) = Parametro(id=:rho, nombre="Persistencia (rho)", ayuda="Cuánto se parece mañana a hoy",
                                           defecto=defecto, rango=(0, maximo), paso=0.01, limites=(0, maximo))
parametro_n(defecto) = Parametro(id=:n, nombre="Puntos del grid (n)", ayuda="Más puntos, más precisión",
                                 defecto=defecto, rango=(10, 300), paso=10, limites=(10, 500), entero=true)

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
                      defecto=200, rango=(10, 500), paso=10, limites=(10, 1000), entero=true)], GrowthModel),
    Modelo("firm_exit", "Cierre de una empresa",
           "¿Seguir abierta o cerrar y vender los activos?",
           [parametro_beta(0.98),
            Parametro(id=:s, nombre="Valor de los activos (s)", ayuda="Lo que se cobra al cerrar",
                      defecto=100, rango=(0, 200), paso=1),
            Parametro(id=:mu, nombre="Beneficio medio (mu)", ayuda="Beneficio por periodo a largo plazo",
                      defecto=2, rango=(0, 4), paso=0.1),
            parametro_rho(0.95, 0.99),
            Parametro(id=:nu, nombre="Volatilidad (nu)", ayuda="Tamaño de los cambios imprevistos del beneficio",
                      defecto=0.1, rango=(0.01, 0.5), paso=0.01, limites=(0.001, 100)),
            parametro_n(200)], FirmExitModel),
    Modelo("research", "Investigación y desarrollo",
           "¿Lanzar ya el producto o seguir mejorándolo?",
           [parametro_beta(0.99),
            Parametro(id=:c, nombre="Coste de investigar (c)", ayuda="Lo que se paga en cada periodo de desarrollo",
                      defecto=0.5, rango=(0, 5), paso=0.1, limites=(0, Inf)),
            parametro_rho(0.9, 0.98),
            Parametro(id=:nu, nombre="Volatilidad (nu)", ayuda="Tamaño de los cambios imprevistos del valor del producto",
                      defecto=5, rango=(0.5, 6), paso=0.5, limites=(0.1, 6)),
            parametro_n(200)], ResearchModel),
    Modelo("american_option", "Opción americana",
           "¿Ejercer hoy la opción de compra o esperar?",
           [Parametro(id=:K, nombre="Precio de ejercicio (K)", ayuda="Precio al que se puede comprar la acción; su media es 10",
                      defecto=10, rango=(5, 15), paso=0.5, limites=(0, Inf)),
            Parametro(id=:T, nombre="Vencimiento (T)", ayuda="Último periodo en que se puede ejercer",
                      defecto=200, rango=(1, 400), paso=1, limites=(1, 1000), entero=true),
            Parametro(id=:r, nombre="Tasa de interés (r)", ayuda="Rendimiento sin riesgo en cada periodo",
                      defecto=0.01, rango=(0.001, 0.1), paso=0.001, limites=(0.0001, 1)),
            parametro_rho(0.98, 0.99),
            Parametro(id=:nu, nombre="Volatilidad (nu)", ayuda="Tamaño de los cambios persistentes del precio",
                      defecto=0.2, rango=(0.01, 0.4), paso=0.01, limites=(0.01, 0.4)),
            Parametro(id=:salto, nombre="Salto pasajero (salto)", ayuda="Subida o bajada del precio que dura un solo periodo",
                      defecto=0.3, rango=(0, 1), paso=0.1, limites=(0, 1)),
            parametro_n(100)], AmericanOptionModel)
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
