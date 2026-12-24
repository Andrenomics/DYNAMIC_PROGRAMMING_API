# src/DynamicProgrammingAPI.jl
module DynamicProgrammingAPI

export JobSearchModel, solve_vfi, validar_modelo, generar_grafico_dp, grafico_bytes,
       create_router, create_app

include("dp_solver.jl")
include("api_routes.jl")

function __init__()
    # GR sin ventana: imprescindible para generar gráficos dentro de un servidor
    get!(ENV, "GKSwstype", "100")
end

end # module
