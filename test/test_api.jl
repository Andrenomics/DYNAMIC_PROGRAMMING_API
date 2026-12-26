# test/test_api.jl: levanta un servidor real en un puerto libre
include("setup.jl")

@testset "API HTTP" begin
    HTTP = DynamicProgrammingAPI.HTTP
    JSON3 = DynamicProgrammingAPI.JSON3
    @test create_router() isa HTTP.Router

    servidor = HTTP.serve!(create_app(), "127.0.0.1", 0)
    base = "http://127.0.0.1:$(HTTP.port(servidor))"
    pedir(metodo, ruta, cuerpo="") = HTTP.request(metodo, base * ruta, [], cuerpo;
                                                  status_exception=false, retry=false)
    tipo(r) = HTTP.header(r, "Content-Type")
    es_png(r) = r.body[1:4] == UInt8[0x89, 0x50, 0x4e, 0x47]

    try
        @testset "solve" begin
            r = pedir("POST", "/solve", """{"beta":0.9,"c":10,"n":20}""")
            @test r.status == 200
            datos = JSON3.read(String(r.body))
            @test datos.converged
            @test datos.parameters.beta == 0.9
            @test length(datos.w_grid) == length(datos.value_function) == 20
            @test pedir("POST", "/solve").status == 200
            @test pedir("POST", "/solve", """{"n":3}""").status == 200

            r = pedir("POST", "/solve", """{"c":500}""")
            @test JSON3.read(String(r.body)).reservation_wage === nothing
        end

        @testset "catálogo de modelos" begin
            r = pedir("GET", "/models")
            @test r.status == 200
            modelos = JSON3.read(String(r.body)).models
            @test Set(m.id for m in modelos) == Set(["mccall", "mccall_separation", "growth",
                                                   "firm_exit", "research", "american_option"])

            # Los valores por defecto y los extremos de los controles web funcionan
            for m in modelos, elegir in (p -> p.default, p -> p.suggested_range[1], p -> p.suggested_range[2])
                params = Dict(p.id => elegir(p) for p in m.parameters)
                r = pedir("POST", "/models/$(m.id)/solve", JSON3.write(params))
                @test r.status == 200
                datos = JSON3.read(String(r.body))
                @test datos.model == m.id
                @test datos.converged
                @test !isempty(datos.summary)
                r = pedir("POST", "/models/$(m.id)/plot", JSON3.write(params))
                @test r.status == 200 && es_png(r)
            end

            # Las rutas sin modelo siguen siendo McCall
            @test pedir("POST", "/solve").body == pedir("POST", "/models/mccall/solve").body

            @test pedir("POST", "/models/nada/solve").status == 404
            @test pedir("POST", "/models/growth/solve", """{"beta":0.999}""").status == 400
            @test pedir("GET", "/models/mccall_separation/plot?alpha=2").status == 400
            @test pedir("GET", "/models/firm_exit/plot?rho=1").status == 400
            @test pedir("POST", "/models/american_option/solve", """{"T":2.5}""").status == 400
        end

        @testset "peticiones inválidas" begin
            for cuerpo in ("{mal", "[1]", """{"beta":1}""", """{"beta":1.5}""", """{"beta":"x"}""",
                           """{"beta":true}""", """{"n":1}""", """{"n":2.5}""", """{"n":1000000}""")
                r = pedir("POST", "/solve", cuerpo)
                @test r.status == 400
                @test JSON3.read(String(r.body)).status == "error"
            end
            @test pedir("GET", "/plot?beta=abc").status == 400
            @test pedir("GET", "/plot?format=gif").status == 400
            @test pedir("GET", "/nada").status == 404
            @test pedir("GET", "/solve").status == 405
        end

        @testset "plot" begin
            defecto = pedir("GET", "/plot")
            @test defecto.status == 200
            @test tipo(defecto) == "image/png"
            @test es_png(defecto)

            otro = pedir("GET", "/plot?beta=0.9&c=20&n=30")
            @test es_png(otro)
            @test otro.body != defecto.body # los parámetros sí cambian el gráfico

            svg = pedir("POST", "/plot", """{"beta":0.9,"format":"svg"}""")
            @test tipo(svg) == "image/svg+xml"
            @test occursin("<svg", String(svg.body))

            @test pedir("GET", "/plot?c=500").status == 200 # sin salario de reserva

            # Peticiones simultáneas
            tareas = [@async(pedir("GET", "/plot?beta=0.$b")) for b in 80:87]
            @test all(r -> r.status == 200 && es_png(r), fetch.(tareas))
        end

        @testset "página interactiva" begin
            r = pedir("GET", "/")
            @test r.status == 200
            @test tipo(r) == "text/html; charset=utf-8"
            @test occursin("<!DOCTYPE html>", String(r.body))
        end

        @testset "CORS" begin
            r = pedir("OPTIONS", "/solve")
            @test r.status == 204
            @test HTTP.header(r, "Access-Control-Allow-Origin") == "*"
            @test HTTP.header(pedir("POST", "/solve", "{mal"), "Access-Control-Allow-Origin") == "*"
        end

        @testset "solve_and_save" begin
            mktempdir() do dir
                cd(dir) do
                    @test pedir("POST", "/solve_and_save", """{"n":10}""").status == 200
                    @test countlines("resultado_modelo_dp.csv") == 10
                end
            end
        end
    finally
        close(servidor)
    end
end
