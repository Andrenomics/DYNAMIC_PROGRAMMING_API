# src/markov.jl: herramientas para modelos con incertidumbre
using SpecialFunctions: erfc

"Probabilidad de que una normal estándar sea menor o igual que `x`."
cdf_normal(x) = erfc(-x / sqrt(2)) / 2

"""
Método de Tauchen: aproxima `x' = (1 - rho) * mu + rho * x + nu * eps`, con `eps` normal
estándar, por una cadena de Markov de `n` estados que cubre `m` desviaciones a cada lado de `mu`.

Devuelve los estados y la matriz `P`, donde `P[i, j]` es la probabilidad de pasar de `i` a `j`.
"""
function tauchen(n::Int, rho::Real, nu::Real; mu::Real = 0.0, m::Real = 3)
    x_max = m * nu / sqrt(1 - rho^2)
    x = collect(range(-x_max, x_max, length=n))
    paso = x[2] - x[1]
    # F[i, j]: probabilidad de acabar por debajo de la frontera entre los estados j y j + 1
    F = [j == n ? 1.0 : cdf_normal((x[j] - rho * x[i] + paso / 2) / nu) for i in 1:n, j in 1:n]
    P = hcat(F[:, 1], diff(F, dims=2))
    return x .+ mu, P
end

"Comprobaciones comunes de los parámetros de `tauchen`."
function validar_proceso(n, rho, nu)
    n >= 2 || throw(ArgumentError("n debe ser al menos 2"))
    0 <= rho < 1 || throw(ArgumentError("rho debe cumplir 0 <= rho < 1"))
    0 < nu < Inf || throw(ArgumentError("nu debe ser un número positivo"))
end
