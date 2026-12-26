# test/test_solver.jl
include("setup.jl")

@testset "Modelo Matemático DP" begin
    model = JobSearchModel(beta=0.95, c=5.0, n=50)
    solucion = solve_vfi(model)

    @test 0 < solucion.iterations < 1000
    @test solucion.converged
    @test model.w_grid[1] <= solucion.reservation_wage <= model.w_grid[end]
    @test solucion.reservation_wage ≈ 76.12244897959184

    # La función de valor es no decreciente respecto al salario
    @test issorted(solucion.value_function)

    # Es un punto fijo del operador de Bellman
    v = solucion.value_function
    @test maximum(abs.(DynamicProgrammingAPI.bellman_operator(model, v) .- v)) < 1e-5

    # Si el subsidio supera cualquier salario, nunca se acepta: v = c / (1 - beta)
    sin_aceptar = solve_vfi(JobSearchModel(c=500.0))
    @test sin_aceptar.reservation_wage === nothing
    @test sin_aceptar.converged
    @test all(isapprox.(sin_aceptar.value_function, 10_000; atol=1e-3))

    @test !solve_vfi(model, max_iter=2).converged

    for malo in (JobSearchModel(beta=1.0), JobSearchModel(beta=1.5),
                 JobSearchModel(beta=-0.1), JobSearchModel(c=Inf),
                 JobSearchModel(alpha=1.1))
        @test_throws ArgumentError solve_vfi(malo)
    end
end

@testset "McCall con despidos" begin
    model = JobSearchModel(alpha=0.1)
    sol = solve_vfi(model)
    @test sol.converged

    # El valor de aceptar cumple su definición recursiva
    v = sol.value_function
    ve = DynamicProgrammingAPI.valor_aceptar(model, v)
    @test ve ≈ model.w_grid .+ model.beta .* (0.9 .* ve .+ 0.1 * sum(v .* model.phi))

    # Si el empleo puede perderse, compensa menos esperar una oferta mejor
    salarios = [solve_vfi(JobSearchModel(alpha=a)).reservation_wage for a in 0:0.1:1]
    @test issorted(salarios, rev=true)
    @test salarios[end] < salarios[1]

    # Si el empleo dura un solo periodo, basta con que pague más que el subsidio
    m = JobSearchModel(alpha=1.0, c=50.0)
    @test solve_vfi(m).reservation_wage == m.w_grid[findfirst(>=(50), m.w_grid)]
end
