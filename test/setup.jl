# test/setup.jl: carga el módulo una sola vez
using Test
using Pkg
Pkg.activate(dirname(@__DIR__))

if !isdefined(Main, :DynamicProgrammingAPI)
    Base.include(Main, joinpath(@__DIR__, "..", "src", "DynamicProgrammingAPI.jl"))
end
using .DynamicProgrammingAPI
