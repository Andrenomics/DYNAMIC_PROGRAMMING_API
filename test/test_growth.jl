# test/test_growth.jl
include("setup.jl")

@testset "Crecimiento óptimo" begin
    # Con delta = 1 hay solución exacta: k' = alpha * beta * k^alpha
    a, b = 0.36, 0.95
    sol = solve_vfi(GrowthModel(alpha=a, beta=b, delta=1.0, n=500))
    paso = sol.k_grid[2] - sol.k_grid[1]
    @test sol.converged
    @test maximum(abs.(sol.policy .- a * b .* sol.k_grid .^ a)) <= paso

    F = a / (1 - a * b)
    E = (log(1 - a * b) + a * b / (1 - a * b) * log(a * b)) / (1 - b)
    @test maximum(abs.(sol.value_function .- (E .+ F .* log.(sol.k_grid)))) < 1e-3

    # Caso general: se acumula por debajo de k* y se reduce por encima
    sol = solve_vfi(GrowthModel())
    @test sol.converged
    @test issorted(sol.value_function)
    @test issorted(sol.policy)
    @test all(>(0), sol.consumption)
    @test sol.policy[1] > sol.k_grid[1]
    @test sol.policy[end] < sol.k_grid[end]

    for malo in (GrowthModel(alpha=1.0), GrowthModel(beta=1.0), GrowthModel(delta=0.0), GrowthModel(n=1))
        @test_throws ArgumentError solve_vfi(malo)
    end
end
