const ABALAB_VERSION = v"0.1.0"

function entry_text(entry::AnalysisEntry)
    entry.status == :ok && return entry.value
    prefix = entry.status == :skipped ? "skipped" : entry.status == :unavailable ? "unavailable" : "error"
    isempty(entry.detail) && return "[$prefix]"
    return "[$prefix: $(entry.detail)]"
end

function render_report(io::IO, report::GroupReport)
    println(io, "Abalab ", ABALAB_VERSION, "\n")
    for (index, section) in enumerate(report.sections)
        index > 1 && println(io)
        println(io, section.first)
        println(io, repeat("-", length(section.first)))
        width = maximum(length(entry.label) for entry in section.second)
        for entry in section.second
            text = entry_text(entry)
            if entry.status == :ok && occursin('\n', text)
                println(io, "  ", entry.label)
                for line in split(text, '\n'; keepempty=true)
                    println(io, "    ", line)
                end
            else
                println(io, "  ", rpad(entry.label, width), "  ", text)
            end
        end
    end
    return nothing
end

render_report(report::GroupReport) = sprint(io -> render_report(io, report))
