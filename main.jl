# main.jl
using Pkg
Pkg.activate(@__DIR__) # Activa el entorno del proyecto, se ejecute desde donde se ejecute

using HTTP

# Cargar explícitamente el archivo del módulo local
include("src/DynamicProgrammingAPI.jl")

# Notar el PUNTO (.) antes de DynamicProgrammingAPI: indica que es un módulo local
using .DynamicProgrammingAPI

# Configurables con variables de entorno
const PUERTO = parse(Int, get(ENV, "PORT", "8080"))
const HOST = get(ENV, "HOST", "127.0.0.1")
const CORS_ORIGIN = get(ENV, "CORS_ORIGIN", "*")

function start_server()
    println("==================================================")
    println(" Iniciando Servidor API de Programación Dinámica")
    println(" Escuchando en: http://$HOST:$PUERTO")
    println(" Rutas disponibles:")
    println("   GET  http://$HOST:$PUERTO/  (página interactiva)")
    println("   GET  http://$HOST:$PUERTO/health")
    println("   GET  http://$HOST:$PUERTO/models")
    println("   POST http://$HOST:$PUERTO/models/{id}/solve")
    println("   GET  http://$HOST:$PUERTO/models/{id}/plot")
    println("   POST http://$HOST:$PUERTO/solve")
    println("   GET  http://$HOST:$PUERTO/plot?beta=0.95&c=5&n=50&format=png")
    println("   POST http://$HOST:$PUERTO/plot")
    println("   POST http://$HOST:$PUERTO/solve_and_save")
    println("==================================================")

    HTTP.serve(create_app(cors_origin=CORS_ORIGIN), HOST, PUERTO)
end

# Iniciar servidor
start_server()
