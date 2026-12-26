# test/test_stopping.jl: modelos de parada óptima
include("setup.jl")

@testset "Tauchen" begin
    D = DynamicProgrammingAPI
    @test D.cdf_normal(0) == 0.5
    @test D.cdf_normal(1.959963984540054) ≈ 0.975

    x, P = D.tauchen(201, 0.9, 1.0, mu=5.0)
    @test all(>=(0), P)
    @test all(isapprox.(sum(P, dims=2), 1))
    # La distribución a largo plazo se parece a la del proceso continuo
    psi = vec((P^2000)[1, :])
    media = sum(psi .* x)
    @test media ≈ 5
    @test sqrt(sum(psi .* (x .- media) .^ 2)) ≈ 1 / sqrt(1 - 0.9^2) rtol = 0.02
end

@testset "Cierre de una empresa" begin
    D = DynamicProgrammingAPI
    m = FirmExitModel()
    sol = solve_vfi(m)
    z, P = D.tauchen(m.n, m.rho, m.nu, mu=m.mu)
    v, w = sol.value_function, sol.no_exit_value

    # Estados del Listing 4.1: media 2 y tres desviaciones a cada lado
    @test z[1] ≈ 2 - 0.3 / sqrt(1 - 0.95^2)
    @test sol.converged
    @test maximum(abs.(max.(m.s, z .+ m.beta .* (P * v)) .- v)) < 1e-5
    @test issorted(v)

    # Sin cierre hay solución exacta, w = (I - beta * P)^-1 z, y poder cerrar nunca resta valor
    exacta = ([i == j for i in 1:m.n, j in 1:m.n] .- m.beta .* P) \ z
    @test maximum(abs.(w .- exacta)) < 1e-3
    @test all(v .>= w .- 1e-6)

    # Se cierra por debajo del umbral, que sube con el valor de los activos
    @test sol.exit == (z .<= sol.exit_threshold)
    umbrales = [solve_vfi(FirmExitModel(s=s)).exit_threshold for s in 95:5:110]
    @test issorted(umbrales) && allunique(umbrales)

    nunca, siempre = solve_vfi(FirmExitModel(s=0.0)), solve_vfi(FirmExitModel(s=500.0))
    @test !any(nunca.exit) && nunca.exit_threshold === nothing
    @test nunca.value_function ≈ nunca.no_exit_value
    @test all(siempre.exit) && siempre.exit_threshold === nothing
    @test all(==(500), siempre.value_function)

    for malo in (FirmExitModel(beta=1.0), FirmExitModel(rho=1.0), FirmExitModel(nu=0.0),
                 FirmExitModel(s=Inf), FirmExitModel(n=1))
        @test_throws ArgumentError solve_vfi(malo)
    end
end

@testset "Investigación y desarrollo" begin
    D = DynamicProgrammingAPI
    m = ResearchModel()
    sol = solve_vfi(m)
    x, P = D.tauchen(m.n, m.rho, m.nu, mu=m.mu)
    v = sol.value_function
    @test sol.converged
    @test maximum(abs.(max.(x, -m.c .+ m.beta .* (P * v)) .- v)) < 1e-5
    @test sol.launch == (x .>= sol.launch_threshold)
    @test x[1] > 0

    # Investigar más caro adelanta el lanzamiento; más volatilidad lo retrasa
    @test issorted([solve_vfi(ResearchModel(c=c)).launch_threshold for c in 0:0.5:2], rev=true)
    @test issorted([solve_vfi(ResearchModel(nu=nu)).launch_threshold for nu in 4.0:6])

    ya = solve_vfi(ResearchModel(c=1000.0))
    @test all(ya.launch) && ya.launch_threshold === nothing && ya.value_function == ya.x_grid

    for malo in (ResearchModel(beta=1.0), ResearchModel(c=-1.0), ResearchModel(rho=-0.1))
        @test_throws ArgumentError solve_vfi(malo)
    end
end

@testset "Opción americana" begin
    D = DynamicProgrammingAPI
    m = AmericanOptionModel()
    sol = solve_vfi(m)
    @test all(>=(0), sol.value_function)
    @test issorted(sol.value_function)
    @test sol.value_function[1] <= sol.price <= sol.value_function[end]

    # Con un solo periodo es el valor esperado de ejercer mañana si compensa
    uno = AmericanOptionModel(T=1)
    z, P = D.tauchen(uno.n, uno.rho, uno.nu, mu=uno.mu)
    pago = [(max(a + 0.3 - 10, 0) + max(a - 0.3 - 10, 0)) / 2 for a in z]
    @test solve_vfi(uno).value_function ≈ P * pago / 1.01

    # Coincide con el operador de valor de continuación del libro (4.16), iterado sobre (t, z)
    corta = AmericanOptionModel(T=12, n=30)
    z, P = D.tauchen(corta.n, corta.rho, corta.nu, mu=corta.mu)
    pago(t, w) = t <= corta.T ? z .+ w .- corta.K : zeros(corta.n)
    function C(h)
        nuevo = similar(h)
        for t in 0:corta.T+1
            u = min(t + 1, corta.T + 1)
            nuevo[:, t+1] = P * (max.(pago(u, 0.3), h[:, u+1]) .+ max.(pago(u, -0.3), h[:, u+1])) ./ 2.02
        end
        return nuevo
    end
    h = foldl((h, _) -> C(h), 1:50, init=zeros(corta.n, corta.T + 2))
    @test h ≈ C(h)
    @test solve_vfi(corta).value_function ≈ h[:, 1]

    # Al acercarse el vencimiento se exige menos para ejercer, hasta llegar a K
    for precios in (sol.exercise_price_up, sol.exercise_price_down)
        @test length(precios) == m.T
        @test issorted(filter(!isnothing, precios), rev=true)
        @test precios[end] ≈ m.K
    end

    # Más tiempo o más volatilidad valen más; un precio de ejercicio mayor vale menos
    precio(; kw...) = solve_vfi(AmericanOptionModel(; kw...)).price
    @test issorted([precio(T=T) for T in (1, 10, 50, 200)])
    @test issorted([precio(nu=nu) for nu in 0.1:0.1:0.4])
    @test issorted([precio(K=K) for K in 8.0:12], rev=true)

    cara = solve_vfi(AmericanOptionModel(K=20.0))
    @test cara.price == 0
    @test all(isnothing, cara.exercise_price_up)

    for malo in (AmericanOptionModel(T=0), AmericanOptionModel(r=0.0), AmericanOptionModel(salto=-1.0),
                 AmericanOptionModel(rho=1.0))
        @test_throws ArgumentError solve_vfi(malo)
    end
end
