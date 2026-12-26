# src/models/american_option.jl

"""
Opción de compra americana (Dynamic Programming Vol. I, §4.2.1): da derecho a comprar una acción
al precio `K` en cualquier periodo de 1 a `T`.

El precio de la acción es `S = Z + W`. `Z` es persistente,
`Z' = (1 - rho) * mu + rho * Z + nu * eps`, y `W` es un salto pasajero que vale `+salto` o
`-salto` con la misma probabilidad. El valor de conservar la opción es

    h(t, z) = beta * E[max(S' - K, h(t + 1, z')) | z],    h(T, z) = 0,    beta = 1 / (1 + r)
"""
@with_kw struct AmericanOptionModel
    K::Float64 = 10.0
    T::Int = 200
    r::Float64 = 0.01
    mu::Float64 = 10.0
    rho::Float64 = 0.98
    nu::Float64 = 0.2
    salto::Float64 = 0.3
    n::Int = 100
end

function validar_modelo(model::AmericanOptionModel)
    @unpack K, T, r, mu, rho, nu, salto, n = model
    isfinite(K) || throw(ArgumentError("K debe ser un número finito"))
    T >= 1 || throw(ArgumentError("T debe ser al menos 1"))
    0 < r < Inf || throw(ArgumentError("r debe ser un número positivo"))
    isfinite(mu) || throw(ArgumentError("mu debe ser un número finito"))
    0 <= salto < Inf || throw(ArgumentError("salto debe ser un número mayor o igual que 0"))
    validar_proceso(n, rho, nu)
    return model
end

"Valor de conservar la opción hoy, si `h` es el valor de conservarla mañana."
function valor_conservar(model::AmericanOptionModel, z, P, h)
    @unpack K, r, salto = model
    esperado = (max.(z .+ salto .- K, h) .+ max.(z .- salto .- K, h)) ./ 2
    return (P * esperado) ./ (1 + r)
end

"""
Resuelve el modelo desde el último periodo hacia atrás. Como hay fecha límite, el resultado es
exacto con una pasada por periodo: `iterations` es `T` y `converged` siempre es `true`.

`value_function` es lo que vale la opción al comprarla (periodo 0) para cada `z`. Los precios
mínimos para ejercer, uno por periodo, dependen del salto de ese día; son `nothing` si no
conviene ejercer en ningún punto del grid.
"""
function solve_vfi(model::AmericanOptionModel)
    validar_modelo(model)
    @unpack K, T, mu, rho, nu, salto, n = model
    z_grid, P = tauchen(n, rho, nu, mu=mu)

    h = zeros(n)
    alza = Vector{Union{Nothing,Float64}}(undef, T)
    baja = similar(alza)
    for t in T:-1:1
        alza[t] = primer_cruce(z_grid .+ salto, z_grid .+ salto .- K .- h)
        baja[t] = primer_cruce(z_grid .- salto, z_grid .- salto .- K .- h)
        h = valor_conservar(model, z_grid, P, h)
    end

    i = (n + 1) / 2 # posición de z = mu, que puede caer entre dos puntos
    precio = (h[floor(Int, i)] + h[ceil(Int, i)]) / 2
    return (; value_function = h, iterations = T, converged = true, z_grid, price = precio,
            exercise_price_up = alza, exercise_price_down = baja)
end

function datos_respuesta(model::AmericanOptionModel, sol)
    primero = filter(!isnothing, [sol.exercise_price_up[1], sol.exercise_price_down[1]])
    consejo = isempty(primero) ? "El primer periodo no conviene ejercerla a ningún precio previsto." :
        "El primer periodo no conviene ejercerla si la acción está por debajo de $(round(minimum(primero), digits=2))."
    return Dict(
        "summary" => "La opción vale $(round(sol.price, digits=3)) si la acción parte de $(model.mu). $consejo",
        "price" => sol.price,
        "z_grid" => sol.z_grid,
        "exercise_price_up" => sol.exercise_price_up,
        "exercise_price_down" => sol.exercise_price_down
    )
end

function construir_grafico(model::AmericanOptionModel, sol)
    valor = plot(sol.z_grid, sol.value_function, label = "Valor de la opción", title = "Valor al comprarla",
                 xlabel = "Componente persistente del precio (z)", ylabel = "Valor",
                 lw = 2.5, color = :navy, legend = :topleft)
    plot!(valor, sol.z_grid, max.(sol.z_grid .- model.K, 0), label = "max(z - K, 0)",
          color = :gray, linestyle = :dot, lw = 2)

    # `nothing` pasa a NaN, que deja un hueco en la línea
    serie(precios) = Float64[something(p, NaN) for p in precios]
    frontera = plot(1:model.T, serie(sol.exercise_price_up), label = "Con salto al alza (+$(model.salto))",
                    title = "Precio mínimo para ejercer", xlabel = "Periodo (t)", ylabel = "Precio de la acción (S)",
                    lw = 2.5, color = :navy, legend = :bottomleft)
    # Tras una bajada pasajera suele convenir esperar hasta el último periodo: no hay línea que dibujar
    if count(!isnothing, sol.exercise_price_down) > 1
        plot!(frontera, 1:model.T, serie(sol.exercise_price_down), label = "Con salto a la baja (-$(model.salto))",
              lw = 2.5, color = :darkorange)
    end
    hline!(frontera, [model.K], label = "K = $(model.K)", color = :crimson, linestyle = :dash, lw = 2)

    return plot(valor, frontera, layout = (1, 2), size = (800, 500), margin = 5Plots.mm,
                titlefontsize = 11, guidefontsize = 9,
                plot_title = "Opción Americana: K=$(model.K), T=$(model.T), r=$(model.r), nu=$(model.nu)",
                plot_titlefontsize = 12)
end
