# src/models/firm_exit.jl

"""
Empresa que puede cerrar (Sargent y Stachurski, Dynamic Programming Vol. I, §4.1.2).

Cada periodo gana `z` si sigue abierta, o cobra `s` por sus activos si cierra para siempre:

    v(z) = max(s, z + beta * E[v(z') | z])

El beneficio sigue `z' = (1 - rho) * mu + rho * z + nu * eps`. El libro escribe la constante
como 0.1, que equivale a `mu = 0.1 / (1 - 0.95) = 2`.
"""
@with_kw struct FirmExitModel
    beta::Float64 = 0.98
    s::Float64 = 100.0
    mu::Float64 = 2.0
    rho::Float64 = 0.95
    nu::Float64 = 0.1
    n::Int = 200
end

function validar_modelo(model::FirmExitModel)
    @unpack beta, s, mu, rho, nu, n = model
    0 <= beta < 1 || throw(ArgumentError("beta debe cumplir 0 <= beta < 1"))
    isfinite(s) || throw(ArgumentError("s debe ser un número finito"))
    isfinite(mu) || throw(ArgumentError("mu debe ser un número finito"))
    validar_proceso(n, rho, nu)
    return model
end

"""
Resuelve el modelo por VFI.

`exit_threshold` es el beneficio por debajo del cual conviene cerrar; es `nothing` si la decisión
es la misma en todo el grid. `no_exit_value` es lo que valdría la empresa si no pudiera cerrar.
"""
function solve_vfi(model::FirmExitModel; kwargs...)
    validar_modelo(model)
    @unpack beta, s, mu, rho, nu, n = model
    z_grid, P = tauchen(n, rho, nu, mu=mu)

    sol = resolver_parada(fill(s, n), z_grid, beta, P; kwargs...)
    cerrar = s .>= sol.continuation_value
    umbral = allequal(cerrar) ? nothing : primer_cruce(z_grid, sol.continuation_value .- s)
    sin_cierre = iterar_valor(w -> z_grid .+ beta .* (P * w), zeros(n); kwargs...).value_function
    return (; sol..., z_grid, exit = cerrar, exit_threshold = umbral, no_exit_value = sin_cierre)
end

function datos_respuesta(::FirmExitModel, sol)
    umbral = sol.exit_threshold
    resumen = !isnothing(umbral) ?
        "Cierra si el beneficio baja de $(round(umbral, digits=2)); si es mayor, sigue abierta." :
        first(sol.exit) ? "Conviene cerrar siempre: vender los activos vale más que cualquier beneficio previsto." :
                          "No conviene cerrar nunca: seguir abierta vale más que vender los activos."
    return Dict(
        "summary" => resumen,
        "exit_threshold" => umbral,
        "z_grid" => sol.z_grid,
        "exit" => sol.exit,
        "continuation_value" => sol.continuation_value,
        "no_exit_value" => sol.no_exit_value
    )
end

function construir_grafico(model::FirmExitModel, sol)
    p = grafico_parada(sol.z_grid, fill(model.s, model.n), sol, sol.exit_threshold,
                       titulo = "Cierre de una Empresa: beta=$(model.beta), s=$(model.s), mu=$(model.mu)",
                       xlabel = "Beneficio actual (z)", nombre_parar = "Valor de cerrar (s)",
                       nombre_umbral = "Umbral de cierre z*")
    plot!(p, sol.z_grid, sol.no_exit_value, label = "Valor si no pudiera cerrar",
          color = :gray, linestyle = :dot, lw = 2)
    return p
end
