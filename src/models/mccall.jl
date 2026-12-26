# src/models/mccall.jl
using Parameters

"""
Modelo de Búsqueda de Empleo de McCall.

`alpha` es la probabilidad de perder el empleo en cada periodo. Con `alpha = 0` (por defecto)
el empleo dura para siempre, que es el modelo original.
"""
@with_kw struct JobSearchModel{T <: Real}
    n::Int = 50
    w_grid::Vector{T} = collect(range(10.0, 100.0, length=n))
    phi::Vector{T} = fill(1.0 / n, n) # Distribución uniforme por defecto
    beta::T = 0.95
    c::T = 5.0
    alpha::T = 0.0
end

"""
Comprueba que los parámetros tengan sentido económico y que VFI pueda converger.
Lanza `ArgumentError` si no es así.
"""
function validar_modelo(model::JobSearchModel)
    @unpack n, w_grid, phi, beta, c, alpha = model
    n >= 2 || throw(ArgumentError("n debe ser al menos 2"))
    length(w_grid) == n || throw(ArgumentError("w_grid debe tener n elementos"))
    length(phi) == n || throw(ArgumentError("phi debe tener n elementos"))
    # Con beta >= 1 el operador de Bellman no es una contracción y v(w) diverge
    0 <= beta < 1 || throw(ArgumentError("beta debe cumplir 0 <= beta < 1"))
    isfinite(c) || throw(ArgumentError("c debe ser un número finito"))
    0 <= alpha <= 1 || throw(ArgumentError("alpha debe cumplir 0 <= alpha <= 1"))
    return model
end

"Valor de rechazar la oferta: subsidio de hoy más el valor esperado de seguir buscando."
valor_esperar(model::JobSearchModel, v) = model.c + model.beta * sum(v .* model.phi)

"""
Valor de aceptar cada salario. Despeja `ve` en
`ve(w) = w + beta * ((1 - alpha) * ve(w) + alpha * E[v])`.
"""
function valor_aceptar(model::JobSearchModel, v)
    @unpack w_grid, phi, beta, alpha = model
    esperanza = sum(v .* phi)
    return (w_grid .+ alpha * beta * esperanza) ./ (1 - beta * (1 - alpha))
end

"""
Operador de Bellman (T): Actualiza la función de valor v dado el estado actual.
"""
bellman_operator(model::JobSearchModel, v) = max.(valor_aceptar(model, v), valor_esperar(model, v))

"""
Resuelve el modelo por Iteración de la Función de Valor (VFI).

`reservation_wage` es `nothing` si ninguna oferta del grid compensa dejar de buscar.
`converged` indica si se alcanzó la tolerancia antes de `max_iter`.
"""
function solve_vfi(model::JobSearchModel; kwargs...)
    validar_modelo(model)
    sol = iterar_valor(v -> bellman_operator(model, v), zeros(model.n); kwargs...)

    v = sol.value_function
    idx = findfirst(valor_aceptar(model, v) .>= valor_esperar(model, v))
    return (; sol..., reservation_wage = isnothing(idx) ? nothing : model.w_grid[idx])
end

function datos_respuesta(model::JobSearchModel, sol)
    w = sol.reservation_wage
    resumen = isnothing(w) ?
        "No conviene aceptar ninguna oferta: el subsidio es mejor que cualquier salario." :
        "Acepta cualquier oferta de $(round(w, digits=2)) o más; si es menor, sigue buscando."
    return Dict(
        "summary" => resumen,
        "reservation_wage" => w,
        "sample_value_function" => first(sol.value_function, 5),
        "w_grid" => model.w_grid
    )
end

"""
Construye el gráfico de la Función de Valor v(w) y marca el Salario de Reserva w* (si existe).
"""
function construir_grafico(model::JobSearchModel, solucion)
    titulo = "Búsqueda de Empleo (McCall): beta=$(model.beta), c=$(model.c)"
    model.alpha > 0 && (titulo *= ", alpha=$(model.alpha)")
    p = plot(
        model.w_grid,
        solucion.value_function,
        label = "Función de Valor v(w)",
        xlabel = "Oferta Salarial (w)",
        ylabel = "Valor Presente Descontado v(w)",
        title = titulo,
        titlefontsize = 12,
        lw = 2.5,
        color = :navy,
        legend = :topleft,
        size = (800, 500),
        margin = 5Plots.mm
    )

    w_star = solucion.reservation_wage
    if !isnothing(w_star)
        vline!(
            p,
            [w_star],
            label = "Salario de Reserva w* = $(round(w_star, digits=2))",
            linestyle = :dash,
            color = :crimson,
            lw = 2
        )
    end
    return p
end
