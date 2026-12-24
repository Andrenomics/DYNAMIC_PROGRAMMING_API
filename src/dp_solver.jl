# src/dp_solver.jl
using Parameters
using Plots

"""
Estructura paramétrica que define el modelo de Búsqueda de Empleo (McCall Job Search Model).
"""
@with_kw struct JobSearchModel{T <: Real}
    n::Int = 50
    w_grid::Vector{T} = collect(range(10.0, 100.0, length=n))
    phi::Vector{T} = fill(1.0 / n, n) # Distribución uniforme por defecto
    beta::T = 0.95
    c::T = 5.0
end

"""
Comprueba que los parámetros tengan sentido económico y que VFI pueda converger.
Lanza `ArgumentError` si no es así.
"""
function validar_modelo(model::JobSearchModel)
    @unpack n, w_grid, phi, beta, c = model
    n >= 2 || throw(ArgumentError("n debe ser al menos 2"))
    length(w_grid) == n || throw(ArgumentError("w_grid debe tener n elementos"))
    length(phi) == n || throw(ArgumentError("phi debe tener n elementos"))
    # Con beta >= 1 el operador de Bellman no es una contracción y v(w) diverge
    0 <= beta < 1 || throw(ArgumentError("beta debe cumplir 0 <= beta < 1"))
    isfinite(c) || throw(ArgumentError("c debe ser un número finito"))
    return model
end

"""
Operador de Bellman (T): Actualiza la función de valor v dado el estado actual.
"""
function bellman_operator(model::JobSearchModel{T}, v::Vector{T}) where {T <: Real}
    @unpack n, w_grid, phi, beta, c = model
    v_next = zeros(T, n)
    esperanza_continuar = c + beta * sum(v .* phi)

    for i in 1:n
        w = w_grid[i]
        valor_aceptar = w / (1 - beta)
        v_next[i] = max(valor_aceptar, esperanza_continuar)
    end

    return v_next
end

"""
Algoritmo de Iteración de la Función de Valor (VFI).

`reservation_wage` es `nothing` si ninguna oferta del grid compensa dejar de buscar.
`converged` indica si se alcanzó la tolerancia antes de `max_iter`.
"""
function solve_vfi(model::JobSearchModel{T}; tol::T = 1e-6, max_iter::Int = 10_000) where {T <: Real}
    validar_modelo(model)

    v = zeros(T, model.n)
    dist = tol + 1.0
    iter = 0

    while dist > tol && iter < max_iter
        v_next = bellman_operator(model, v)
        dist = maximum(abs.(v_next .- v))
        v = v_next
        iter += 1
    end

    esperanza = model.c + model.beta * sum(v .* model.phi)
    w_res_idx = findfirst(w -> (w / (1 - model.beta)) >= esperanza, model.w_grid)
    w_star = isnothing(w_res_idx) ? nothing : model.w_grid[w_res_idx]

    return (value_function = v, reservation_wage = w_star, iterations = iter, converged = dist <= tol)
end

"""
Construye el gráfico de la Función de Valor v(w) y marca el Salario de Reserva w* (si existe).
"""
function construir_grafico(model::JobSearchModel, solucion)
    gr()
    p = plot(
        model.w_grid,
        solucion.value_function,
        label = "Función de Valor v(w)",
        xlabel = "Oferta Salarial (w)",
        ylabel = "Valor Presente Descontado v(w)",
        title = "Búsqueda de Empleo (McCall): beta=$(model.beta), c=$(model.c)",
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

const FORMATOS_GRAFICO = Dict("png" => MIME("image/png"), "svg" => MIME("image/svg+xml"))

# GR usa estado global: dos peticiones simultáneas no pueden dibujar a la vez
const GRAFICO_LOCK = ReentrantLock()

"""
Genera el gráfico en memoria y devuelve sus bytes. `formato` es "png" o "svg".
"""
function grafico_bytes(model::JobSearchModel, solucion; formato::String="png")
    haskey(FORMATOS_GRAFICO, formato) || throw(ArgumentError("format debe ser \"png\" o \"svg\""))
    lock(GRAFICO_LOCK) do
        io = IOBuffer()
        show(io, FORMATOS_GRAFICO[formato], construir_grafico(model, solucion))
        return take!(io)
    end
end

"""
Guarda el gráfico en disco como PNG y retorna la ruta del archivo generado.
"""
function generar_grafico_dp(model::JobSearchModel, solucion; filename::String="grafico_dp.png")
    write(filename, grafico_bytes(model, solucion))
    return filename
end
