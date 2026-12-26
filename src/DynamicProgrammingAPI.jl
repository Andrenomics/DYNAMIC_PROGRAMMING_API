# src/DynamicProgrammingAPI.jl
module DynamicProgrammingAPI

export JobSearchModel, GrowthModel, FirmExitModel, ResearchModel, AmericanOptionModel,
       solve_vfi, validar_modelo, generar_grafico_dp, grafico_bytes, create_router, create_app

include("vfi.jl")
include("markov.jl")
include("graficos.jl")
include("parada_optima.jl")
include("models/mccall.jl")
include("models/growth.jl")
include("models/firm_exit.jl")
include("models/research.jl")
include("models/american_option.jl")
include("catalogo.jl")
include("api_routes.jl")

function __init__()
    # GR sin ventana: imprescindible para generar gráficos dentro de un servidor
    get!(ENV, "GKSwstype", "100")
end

end # module
