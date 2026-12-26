# test/runtests.jl
# Cada archivo es independiente y también puede ejecutarse por separado.
using Test

@testset "Pruebas de Programación Dinámica y API" begin
    include("test_solver.jl")
    include("test_growth.jl")
    include("test_stopping.jl")
    include("test_api.jl")
end
