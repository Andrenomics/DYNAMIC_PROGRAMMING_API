# src/parada_optima.jl: piezas comunes de los modelos en los que solo se decide parar o seguir

"""
Resuelve por VFI `v(x) = max(parar(x), seguir(x) + beta * E[v(x') | x])`.

`continuation_value` es el valor de no parar hoy y decidir de nuevo mañana.
"""
function resolver_parada(parar, seguir, beta, P; kwargs...)
    continuar(v) = seguir .+ beta .* (P * v)
    sol = iterar_valor(v -> max.(parar, continuar(v)), zeros(size(P, 1)); kwargs...)
    return (; sol..., continuation_value = continuar(sol.value_function))
end

"""
Primer `x` en el que `d` deja de ser negativo, interpolando entre puntos del grid.
Es `x[1]` si nunca es negativo y `nothing` si lo es siempre.
"""
function primer_cruce(x, d)
    i = findfirst(>=(0), d)
    (isnothing(i) || i == 1) && return isnothing(i) ? nothing : x[1]
    return x[i-1] - d[i-1] * (x[i] - x[i-1]) / (d[i] - d[i-1])
end

"Gráfico común: valor de parar, valor de continuar y umbral a partir del cual cambia la decisión."
function grafico_parada(x, parar, sol, umbral; titulo, xlabel, nombre_parar, nombre_umbral)
    p = plot(x, sol.value_function, label = "Función de Valor v*", title = titulo, titlefontsize = 12,
             xlabel = xlabel, ylabel = "Valor", lw = 5, alpha = 0.35, color = :navy,
             legend = :topleft, size = (800, 500), margin = 5Plots.mm)
    plot!(p, x, sol.continuation_value, label = "Valor de continuar", lw = 2, color = :navy)
    plot!(p, x, parar, label = nombre_parar, lw = 2, color = :darkorange)
    isnothing(umbral) || vline!(p, [umbral], label = "$nombre_umbral = $(round(umbral, digits=2))",
                                linestyle = :dash, color = :crimson, lw = 2)
    return p
end
