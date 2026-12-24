# src/api_routes.jl
using HTTP
using JSON3
using DelimitedFiles

const N_MAX = 5_000 # Evita que una sola petición acapare el servidor
const ARCHIVO_CSV = "resultado_modelo_dp.csv"
const PAGINA_WEB = joinpath(@__DIR__, "..", "web", "index.html")
const CSV_LOCK = ReentrantLock()

"Error causado por la petición del cliente (se responde con 400)."
struct PeticionInvalida <: Exception
    mensaje::String
end

json_response(status, datos) =
    HTTP.Response(status, ["Content-Type" => "application/json; charset=utf-8"], JSON3.write(datos))

error_response(status, mensaje) = json_response(status, Dict("status" => "error", "message" => mensaje))

"""
Ejecuta un controlador: los errores del cliente dan 400; los internos, 500 y quedan en el log.
"""
function con_errores(handler)
    return function (req::HTTP.Request)
        try
            return handler(req)
        catch e
            e isa PeticionInvalida && return error_response(400, e.mensaje)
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

"Convierte un parámetro a número finito; acepta texto porque la query string siempre lo es."
function leer_numero(params, clave::Symbol, defecto)
    valor = get(params, clave, defecto)
    numero = valor isa AbstractString ? tryparse(Float64, valor) : valor
    if !(numero isa Real) || numero isa Bool || !isfinite(numero)
        throw(PeticionInvalida("$clave debe ser un número"))
    end
    return Float64(numero)
end

"Construye y resuelve el modelo a partir de los parámetros de la petición."
function resolver(params)
    n = leer_numero(params, :n, 50)
    (isinteger(n) && 2 <= n <= N_MAX) ||
        throw(PeticionInvalida("n debe ser un entero entre 2 y $N_MAX"))

    model = JobSearchModel(
        beta = leer_numero(params, :beta, 0.95),
        c = leer_numero(params, :c, 5.0),
        n = Int(n)
    )
    try
        validar_modelo(model)
    catch e
        e isa ArgumentError ? throw(PeticionInvalida(e.msg)) : rethrow()
    end
    return model, solve_vfi(model)
end

"""
Controlador POST /solve: Devuelve resultados en formato JSON.
"""
function solve_handler(req::HTTP.Request)
    model, solucion = resolver(leer_parametros(req))
    v = solucion.value_function
    return json_response(200, Dict(
        "status" => "success",
        "parameters" => Dict("beta" => model.beta, "c" => model.c, "n" => model.n),
        "reservation_wage" => solucion.reservation_wage,
        "iterations" => solucion.iterations,
        "converged" => solucion.converged,
        "sample_value_function" => first(v, 5),
        "w_grid" => model.w_grid,
        "value_function" => v
    ))
end

"""
Controlador GET y POST /plot: Devuelve la gráfica del modelo en PNG o SVG.
"""
function plot_handler(req::HTTP.Request)
    params = leer_parametros(req)
    formato = get(params, :format, "png")
    (formato isa AbstractString && haskey(FORMATOS_GRAFICO, formato)) ||
        throw(PeticionInvalida("format debe ser \"png\" o \"svg\""))

    model, solucion = resolver(params)
    imagen = grafico_bytes(model, solucion, formato=String(formato))
    return HTTP.Response(200, ["Content-Type" => string(FORMATOS_GRAFICO[formato])], imagen)
end

"""
Controlador POST /solve_and_save: Resuelve el modelo y guarda los vectores en un archivo CSV.
"""
function solve_and_save_handler(req::HTTP.Request)
    model, solucion = resolver(leer_parametros(req))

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
    HTTP.register!(router, "POST", "/solve", con_errores(solve_handler))
    HTTP.register!(router, "GET", "/plot", con_errores(plot_handler))
    HTTP.register!(router, "POST", "/plot", con_errores(plot_handler))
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
