# src/vfi.jl: algoritmo común a todos los modelos

"""
Aplica el operador `T` desde `v` hasta que dos iteraciones seguidas difieran menos que `tol`.
"""
function iterar_valor(T, v::Vector{Float64}; tol::Real = 1e-6, max_iter::Int = 10_000)
    dist = Inf
    iter = 0
    while dist > tol && iter < max_iter
        v_next = T(v)
        dist = maximum(abs.(v_next .- v))
        v = v_next
        iter += 1
    end
    return (value_function = v, iterations = iter, converged = dist <= tol)
end
