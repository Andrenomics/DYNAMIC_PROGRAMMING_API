# src/models/research.jl

"""
Investigación y desarrollo con coste constante (Dynamic Programming Vol. I, §4.2.2.1).

La empresa puede lanzar hoy su producto y cobrar `x` una sola vez, o pagar `c` y seguir
desarrollándolo:

    v(x) = max(x, -c + beta * E[v(x') | x])

El libro no fija el proceso de `x`. Aquí es `x' = (1 - rho) * mu + rho * x + nu * eps`.
"""
@with_kw struct ResearchModel
    beta::Float64 = 0.99
    c::Float64 = 0.5
    mu::Float64 = 100.0
    rho::Float64 = 0.9
    nu::Float64 = 5.0
    n::Int = 200
end

function validar_modelo(model::ResearchModel)
    @unpack beta, c, mu, rho, nu, n = model
    0 <= beta < 1 || throw(ArgumentError("beta debe cumplir 0 <= beta < 1"))
    0 <= c < Inf || throw(ArgumentError("c debe ser un número mayor o igual que 0"))
    isfinite(mu) || throw(ArgumentError("mu debe ser un número finito"))
    validar_proceso(n, rho, nu)
    return model
end

"""
Resuelve el modelo por VFI. `launch_threshold` es el valor de mercado a partir del cual conviene
lanzar; es `nothing` si la decisión es la misma en todo el grid.
"""
function solve_vfi(model::ResearchModel; kwargs...)
    validar_modelo(model)
    @unpack beta, c, mu, rho, nu, n = model
    x_grid, P = tauchen(n, rho, nu, mu=mu)

    sol = resolver_parada(x_grid, fill(-c, n), beta, P; kwargs...)
    lanzar = x_grid .>= sol.continuation_value
    umbral = allequal(lanzar) ? nothing : primer_cruce(x_grid, x_grid .- sol.continuation_value)
    return (; sol..., x_grid, launch = lanzar, launch_threshold = umbral)
end

function datos_respuesta(::ResearchModel, sol)
    umbral = sol.launch_threshold
    resumen = !isnothing(umbral) ?
        "Lanza el producto cuando valga $(round(umbral, digits=2)) o más; si vale menos, sigue desarrollándolo." :
        first(sol.launch) ? "Conviene lanzar el producto ya, valga lo que valga: seguir desarrollándolo no compensa." :
                            "Conviene seguir desarrollando el producto en todos los casos."
    return Dict(
        "summary" => resumen,
        "launch_threshold" => umbral,
        "x_grid" => sol.x_grid,
        "launch" => sol.launch,
        "continuation_value" => sol.continuation_value
    )
end

construir_grafico(model::ResearchModel, sol) =
    grafico_parada(sol.x_grid, sol.x_grid, sol, sol.launch_threshold,
                   titulo = "Investigación y Desarrollo: beta=$(model.beta), c=$(model.c), nu=$(model.nu)",
                   xlabel = "Valor de mercado del producto (x)", nombre_parar = "Valor de lanzar (x)",
                   nombre_umbral = "Umbral de lanzamiento x*")
