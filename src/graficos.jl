# src/graficos.jl: cada modelo define su propio método de `construir_grafico`
using Plots

const FORMATOS_GRAFICO = Dict("png" => MIME("image/png"), "svg" => MIME("image/svg+xml"))

# GR usa estado global: dos peticiones simultáneas no pueden dibujar a la vez
const GRAFICO_LOCK = ReentrantLock()

"""
Genera el gráfico en memoria y devuelve sus bytes. `formato` es "png" o "svg".
"""
function grafico_bytes(model, solucion; formato::String="png")
    haskey(FORMATOS_GRAFICO, formato) || throw(ArgumentError("format debe ser \"png\" o \"svg\""))
    lock(GRAFICO_LOCK) do
        gr()
        io = IOBuffer()
        show(io, FORMATOS_GRAFICO[formato], construir_grafico(model, solucion))
        return take!(io)
    end
end

"""
Guarda el gráfico en disco como PNG y retorna la ruta del archivo generado.
"""
function generar_grafico_dp(model, solucion; filename::String="grafico_dp.png")
    write(filename, grafico_bytes(model, solucion))
    return filename
end
