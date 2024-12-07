module Abalab
using GAP

include("Types.jl")
include("Groups.jl")
include("Analysis.jl")
include("Rendering.jl")
include("CLI.jl")

export AnalysisEntry
export GroupReport
export Group
export analyze_group
export construct_group
export main
export parse_group_spec
export render_report

end
