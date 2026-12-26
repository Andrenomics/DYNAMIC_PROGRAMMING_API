# src/models/growth.jl

"""
Modelo de Crecimiento Óptimo determinista, con utilidad `log(consumo)` y producción `k^alpha`:

    v(k) = max_{k'} log(k^alpha + (1 - delta) * k - k') + beta * v(k')

Con `delta = 1` (el capital se consume por completo al producir) existe solución exacta:
`k' = alpha * beta * k^alpha`.
"""
@with_kw struct GrowthModel
    alpha::Float64 = 0.36
    beta::Float64 = 0.95
    delta::Float64 = 0.1
    n::Int = 200
end

function validar_modelo(model::GrowthModel)
    @unpack alpha, beta, delta, n = model
    0 < alpha < 1 || throw(ArgumentError("alpha debe cumplir 0 < alpha < 1"))
    0 < beta < 1 || throw(ArgumentError("beta debe cumplir 0 < beta < 1"))
    0 < delta <= 1 || throw(ArgumentError("delta debe cumplir 0 < delta <= 1"))
    n >= 2 || throw(ArgumentError("n debe ser al menos 2"))
    return model
end

"Capital en el que la economía se estabiliza: el rendimiento de invertir iguala a la impaciencia."
capital_estacionario(m::GrowthModel) = (m.alpha / (1 / m.beta - 1 + m.delta))^(1 / (1 - m.alpha))

"""
Mejor `k'` del grid para cada `k`. `u[j, i]` es la utilidad de pasar de `k[i]` a `k[j]`.
La elección óptima crece con `k`, así que cada búsqueda empieza donde acabó la anterior.
"""
function paso_bellman(u::Matrix{Float64}, beta::Float64, v::Vector{Float64})
    n = length(v)
    v_next = similar(v)
    eleccion = Vector{Int}(undef, n)
    j_min = 1
    for i in 1:n
        mejor, j_mejor = -Inf, j_min
        for j in j_min:n
            valor = u[j, i] + beta * v[j]
            valor > mejor && ((mejor, j_mejor) = (valor, j))
        end
        v_next[i] = mejor
        eleccion[i] = j_min = j_mejor
    end
    return v_next, eleccion
end

"""
Resuelve el modelo por VFI. `policy` es el capital `k'` que conviene elegir en cada `k`.
"""
function solve_vfi(model::GrowthModel; kwargs...)
    validar_modelo(model)
    @unpack alpha, beta, delta, n = model

    k_star = capital_estacionario(model)
    k_grid = collect(range(0.2k_star, 1.8k_star, length=n))
    recursos = k_grid .^ alpha .+ (1 - delta) .* k_grid
    u = [r > k ? log(r - k) : -Inf for k in k_grid, r in recursos]

    sol = iterar_valor(v -> first(paso_bellman(u, beta, v)), zeros(n); kwargs...)
    policy = k_grid[last(paso_bellman(u, beta, sol.value_function))]
    return (; sol..., k_grid, policy, consumption = recursos .- policy, steady_state = k_star)
end

function datos_respuesta(::GrowthModel, sol)
    k = round(sol.steady_state, sigdigits=4)
    return Dict(
        "summary" => "La economía tiende a un capital de $k: por debajo conviene acumular; por encima, reducirlo.",
        "steady_state" => sol.steady_state,
        "k_grid" => sol.k_grid,
        "policy" => sol.policy,
        "consumption" => sol.consumption
    )
end

function construir_grafico(model::GrowthModel, sol)
    k_star = sol.steady_state
    valor = plot(sol.k_grid, sol.value_function, label = "", title = "Función de Valor v(k)",
                 xlabel = "Capital hoy (k)", ylabel = "v(k)", lw = 2.5, color = :navy)

    politica = plot(sol.k_grid, sol.policy, label = "Capital elegido k'", title = "Decisión óptima",
                    xlabel = "Capital hoy (k)", ylabel = "Capital mañana (k')",
                    lw = 2.5, color = :navy, legend = :topleft)
    plot!(politica, sol.k_grid, sol.k_grid, label = "k' = k", color = :gray, linestyle = :dot, lw = 2)
    vline!(politica, [k_star], label = "k* = $(round(k_star, sigdigits=4))",
           color = :crimson, linestyle = :dash, lw = 2)

    return plot(valor, politica, layout = (1, 2), size = (800, 500), margin = 5Plots.mm,
                titlefontsize = 11, guidefontsize = 9,
                plot_title = "Crecimiento Óptimo: alpha=$(model.alpha), beta=$(model.beta), delta=$(model.delta)",
                plot_titlefontsize = 12)
end
