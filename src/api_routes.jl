# src/api_routes.jl
using HTTP
using JSON3
using DelimitedFiles

const ARCHIVO_CSV = "resultado_modelo_dp.csv"
const PAGINA_WEB = joinpath(@__DIR__, "..", "web", "index.html")
const CSV_LOCK = ReentrantLock()

"Error causado por la petición del cliente (se responde con 400 si no se indica otro código)."
struct PeticionInvalida <: Exception
    mensaje::String
    status::Int
end
PeticionInvalida(mensaje) = PeticionInvalida(mensaje, 400)

json_response(status, datos) =
    HTTP.Response(status, ["Content-Type" => "application/json; charset=utf-8"], JSON3.write(datos))

error_response(status, mensaje) = json_response(status, Dict("status" => "error", "message" => mensaje))

"""
Ejecuta un controlador: los errores del cliente dan 4xx; los internos, 500 y quedan en el log.
"""
function con_errores(handler)
    return function (req::HTTP.Request)
        try
            return handler(req)
        catch e
            e isa PeticionInvalida && return error_response(e.status, e.mensaje)
            @error "Error interno" exception = (e, catch_backtrace())
            return error_response(500, "Error interno del servidor")
        end
    end
end

"Lee los parámetros del cuerpo JSON (POST) o de la query string (GET)."
function leer_parametros(req::HTTP.Request)
    if req.method == "GET"
        try
            query = HTTP.URIs.queryparams(HTTP.URIs.URI(req.target))
            return Dict{Symbol,Any}(Symbol(k) => v for (k, v) in query)
        catch
            throw(PeticionInvalida("La query string no es válida"))
        end
    end

    texto = String(req.body)
    isempty(strip(texto)) && return Dict{Symbol,Any}()
    datos = try
        JSON3.read(texto)
    catch
        throw(PeticionInvalida("El cuerpo no es JSON válido"))
    end
    datos isa JSON3.Object || throw(PeticionInvalida("El cuerpo debe ser un objeto JSON"))
    return Dict{Symbol,Any}(pairs(datos))
end

"Convierte un parámetro a número y comprueba sus límites; acepta texto por la query string."
function leer_parametro(params, p::Parametro)
    valor = get(params, p.id, p.defecto)
    x = valor isa AbstractString ? tryparse(Float64, valor) : valor
    if !(x isa Real) || x isa Bool || !isfinite(x)
        throw(PeticionInvalida("$(p.id) debe ser un número"))
    end
    x = Float64(x)

    minimo, maximo = p.limites
    if p.entero
        (isinteger(x) && minimo <= x <= maximo) ||
            throw(PeticionInvalida("$(p.id) debe ser un entero entre $(Int(minimo)) y $(Int(maximo))"))
        return Int(x)
    end
    minimo <= x <= maximo || throw(PeticionInvalida("$(p.id) debe estar entre $minimo y $maximo"))
    return x
end

"Modelo indicado en la ruta; las rutas sin modelo (/solve, /plot) usan McCall."
function modelo_pedido(req::HTTP.Request)
    id = HTTP.getparam(req, "id", "mccall")
    info = buscar_modelo(id)
    isnothing(info) && throw(PeticionInvalida("Modelo no encontrado. Consulta GET /models", 404))
    return info
end

"Construye y resuelve el modelo. Devuelve también los parámetros usados."
function resolver(info::Modelo, params)
    usados = Dict(p.id => leer_parametro(params, p) for p in info.parametros)
    model = info.construir(; usados...)
    try
        validar_modelo(model)
    catch e
        e isa ArgumentError ? throw(PeticionInvalida(e.msg)) : rethrow()
    end
    return model, solve_vfi(model), usados
end

"""
Controlador GET /models: Lista los modelos y sus parámetros.
"""
models_handler(req::HTTP.Request) = json_response(200, Dict("models" => describir.(MODELOS)))

"""
Controlador POST /solve y /models/{id}/solve: Devuelve resultados en formato JSON.
"""
function solve_handler(req::HTTP.Request)
    info = modelo_pedido(req)
    model, solucion, usados = resolver(info, leer_parametros(req))
    comunes = Dict(
        "status" => "success",
        "model" => info.id,
        "parameters" => usados,
        "iterations" => solucion.iterations,
        "converged" => solucion.converged,
        "value_function" => solucion.value_function
    )
    return json_response(200, merge(comunes, datos_respuesta(model, solucion)))
end

"""
Controlador GET y POST /plot y /models/{id}/plot: Devuelve la gráfica en PNG o SVG.
"""
function plot_handler(req::HTTP.Request)
    info = modelo_pedido(req)
    params = leer_parametros(req)
    formato = get(params, :format, "png")
    (formato isa AbstractString && haskey(FORMATOS_GRAFICO, formato)) ||
        throw(PeticionInvalida("format debe ser \"png\" o \"svg\""))

    model, solucion, _ = resolver(info, params)
    imagen = grafico_bytes(model, solucion, formato=String(formato))
    return HTTP.Response(200, ["Content-Type" => string(FORMATOS_GRAFICO[formato])], imagen)
end

"""
Controlador POST /solve_and_save: Resuelve McCall y guarda los vectores en un archivo CSV.
"""
function solve_and_save_handler(req::HTTP.Request)
    model, solucion, _ = resolver(buscar_modelo("mccall"), leer_parametros(req))

    # Matriz de datos para el CSV (Columna 1: Salario w, Columna 2: Valor v(w))
    lock(CSV_LOCK) do
        writedlm(ARCHIVO_CSV, hcat(model.w_grid, solucion.value_function), ',')
    end

    return json_response(200, Dict(
        "status" => "success",
        "message" => "Resultados guardados exitosamente en $ARCHIVO_CSV",
        "reservation_wage" => solucion.reservation_wage,
        "converged" => solucion.converged,
        "csv_file" => ARCHIVO_CSV
    ))
end

"""
Controlador GET /: Devuelve la página interactiva.
"""
pagina_handler(req::HTTP.Request) =
    HTTP.Response(200, ["Content-Type" => "text/html; charset=utf-8"], read(PAGINA_WEB))

"""
Enrutador principal de la API.
"""
function create_router()
    router = HTTP.Router(
        req -> error_response(404, "Ruta no encontrada"),
        req -> error_response(405, "Método no permitido en esta ruta")
    )

    HTTP.register!(router, "GET", "/", con_errores(pagina_handler))
    HTTP.register!(router, "GET", "/health", req -> HTTP.Response(200, "API DP Activa y Saludable"))
    HTTP.register!(router, "GET", "/models", con_errores(models_handler))
    for prefijo in ("", "/models/{id}")
        HTTP.register!(router, "POST", "$prefijo/solve", con_errores(solve_handler))
        HTTP.register!(router, "GET", "$prefijo/plot", con_errores(plot_handler))
        HTTP.register!(router, "POST", "$prefijo/plot", con_errores(plot_handler))
    end
    HTTP.register!(router, "POST", "/solve_and_save", con_errores(solve_and_save_handler))

    return router
end

"""
Aplicación completa: el enrutador más CORS, para poder llamarla desde un navegador.
"""
function create_app(; cors_origin::String="*")
    router = create_router()
    return function (req::HTTP.Request)
        resp = req.method == "OPTIONS" ? HTTP.Response(204) : router(req)
        HTTP.setheader(resp, "Access-Control-Allow-Origin" => cors_origin)
        HTTP.setheader(resp, "Access-Control-Allow-Methods" => "GET, POST, OPTIONS")
        HTTP.setheader(resp, "Access-Control-Allow-Headers" => "Content-Type")
        return resp
    end
end
