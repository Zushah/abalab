struct Group
    source::String
    kind::Symbol
    label::String
    parameters::Vector{Int}
    expression::Union{Nothing,String}
end

struct AnalysisEntry
    label::String
    status::Symbol
    value::String
    detail::String
    function AnalysisEntry(label, status, value="", detail="")
        status in (:ok, :skipped, :unavailable, :error) || throw(ArgumentError("invalid analysis status: $status"))
        new(String(label), status, String(value), String(detail))
    end
end

struct GroupReport
    spec::Group
    sections::Vector{Pair{String,Vector{AnalysisEntry}}}
    full::Bool
end
