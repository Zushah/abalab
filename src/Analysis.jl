const DEFAULT_STRUCTURE_LIMIT = big(100_000)
const DEFAULT_CLASS_LIMIT = big(100_000)
const DEFAULT_GENERATOR_LIMIT = big(50_000)
const DEFAULT_COMPOSITION_LIMIT = big(100_000)
const FULL_COMPOSITION_LIMIT = big(10_000_000)
const LIBRARY_ID_LIMIT = big(2_000)
const FULL_ELEMENT_LIMIT = big(100_000)
const FULL_SUBGROUP_LIMIT = big(2_000)
const DEFAULT_LATTICE_ORDER_LIMIT = big(64)
const DEFAULT_LATTICE_NODE_LIMIT = 40
const FULL_LATTICE_ORDER_LIMIT = big(128)
const FULL_LATTICE_NODE_LIMIT = 120

struct LatticeSizeLimit <: Exception
    count::BigInt
    limit::Int
end

gap_bool(value) = value == true ? "yes" : "no"

function safe_entry(label::AbstractString, compute::Function; skip::Union{Nothing,String}=nothing)
    skip === nothing || return AnalysisEntry(label, :skipped, "", skip)
    try
        value = compute()
        value === GAP.Globals.fail && return AnalysisEntry(label, :unavailable, "", "GAP returned fail")
        return AnalysisEntry(label, :ok, string(value), "")
    catch err
        message = sprint(showerror, err; context=:compact => true)
        message = replace(message, '\n' => ' ')
        length(message) > 160 && (message = first(message, 157) * "...")
        return AnalysisEntry(label, :error, "", message)
    end
end

function applicable_entry(label::AbstractString, predicate::Function, reason::AbstractString, compute::Function)
    try
        predicate() == true || return AnalysisEntry(label, :unavailable, "", reason)
    catch err
        return safe_entry(label, () -> throw(err))
    end
    return safe_entry(label, compute)
end

function prime_factorization(order::BigInt)
    factors = [BigInt(x) for x in GAP.Globals.FactorsInt(GAP.GapInt(order))]
    isempty(factors) && return "1"
    counts = Pair{BigInt,Int}[]
    for factor in factors
        if !isempty(counts) && last(counts).first == factor
            counts[end] = factor => last(counts).second + 1
        else
            push!(counts, factor => 1)
        end
    end
    return join((power == 1 ? "$prime" : "$prime^$power" for (prime, power) in counts), " × ")
end

function group_representation(group)
    G = GAP.Globals
    G.IsPermGroup(group) == true && return "permutation group"
    G.IsPcGroup(group) == true && return "polycyclic group"
    G.IsMatrixGroup(group) == true && return "matrix group"
    return "general GAP group"
end

function order_distribution(group)
    counts = Dict{BigInt,Int}()
    for element in GAP.Globals.Elements(group)
        order = BigInt(GAP.Globals.Order(element))
        counts[order] = get(counts, order, 0) + 1
    end
    return join(("$order→$(counts[order])" for order in sort!(collect(keys(counts)))), ", ")
end

function class_data(group, datum::Symbol)
    classes = GAP.Globals.ConjugacyClasses(group)
    values = if datum == :sizes
        [BigInt(GAP.Globals.Size(class)) for class in classes]
    else
        [BigInt(GAP.Globals.Order(GAP.Globals.Representative(class))) for class in classes]
    end
    return join(values, ", ")
end

function composition_factor_orders(group)
    G = GAP.Globals
    series = G.CompositionSeries(group)
    length = Int(G.Length(series))
    orders = BigInt[]
    for index in 1:(length - 1)
        push!(orders, BigInt(G.Size(series[index])) ÷ BigInt(G.Size(series[index + 1])))
    end
    return isempty(orders) ? "none (composition length 0)" : join(orders, ", ") * " (composition length $(length - 1))"
end

function library_identifier(group, order::BigInt)
    GAP.Globals.IdGroupsAvailable(Int(order)) == true || return "not present in GAP's Small Groups Library"
    id = GAP.Globals.IdGroup(group)
    return "[$(join((string(Int(x)) for x in id), ", "))]"
end

function append_lattice_tree!(lines::Vector{String}, node::Int, prefix::String, connector::String, labels::Vector{String}, subgroup_orders::Vector{BigInt}, covers::Vector{Vector{Int}}, expanded::Set{Int})
    shared = node in expanded
    shared_note = shared ? " [shared]" : ""
    push!(lines, prefix * connector * labels[node] * " [order $(subgroup_orders[node])]" * shared_note)
    shared && return
    push!(expanded, node)
    children = covers[node]
    child_prefix = connector == "" ? prefix : prefix * (connector == "└── " ? "    " : "│   ")
    for (index, child) in enumerate(children)
        child_connector = index == length(children) ? "└── " : "├── "
        append_lattice_tree!(lines, child, child_prefix, child_connector, labels, subgroup_orders, covers, expanded)
    end
end

function subgroup_lattice_ascii(group, node_limit::Int)
    G = GAP.Globals
    lattice = G.LatticeSubgroups(group)
    classes = G.ConjugacyClassesSubgroups(lattice)
    count = sum((BigInt(G.Size(class)) for class in classes); init=big(0))
    count > node_limit && throw(LatticeSizeLimit(count, node_limit))
    subgroups = Any[]
    descriptions = String[]
    subgroup_orders = BigInt[]
    for class in classes
        representative = G.Representative(class)
        class_order = BigInt(G.Size(representative))
        description = try
            String(G.StructureDescription(representative))
        catch
            "group(order $class_order)"
        end
        description = replace(description, '×' => 'x', '→' => '-')
        members = collect(G.AsList(class))
        append!(subgroups, members)
        append!(descriptions, fill(description, length(members)))
        append!(subgroup_orders, fill(class_order, length(members)))
    end
    permutation = sortperm(eachindex(subgroups); by=index -> (subgroup_orders[index], descriptions[index], index))
    subgroups = subgroups[permutation]
    descriptions = descriptions[permutation]
    subgroup_orders = subgroup_orders[permutation]
    node_count = length(subgroups)
    totals = Dict{Tuple{BigInt,String},Int}()
    for index in eachindex(subgroups)
        key = (subgroup_orders[index], descriptions[index])
        totals[key] = get(totals, key, 0) + 1
    end
    seen = Dict{Tuple{BigInt,String},Int}()
    labels = String[]
    for index in eachindex(subgroups)
        key = (subgroup_orders[index], descriptions[index])
        seen[key] = get(seen, key, 0) + 1
        suffix = totals[key] == 1 ? "" : "#$(seen[key])"
        normal = G.IsNormal(group, subgroups[index]) == true ? "*" : ""
        push!(labels, "H$index=$(descriptions[index])$suffix$normal")
    end
    contains = falses(node_count, node_count)
    for upper in 1:node_count, lower in 1:node_count
        subgroup_orders[lower] < subgroup_orders[upper] || continue
        subgroup_orders[upper] % subgroup_orders[lower] == 0 || continue
        contains[upper, lower] = G.IsSubgroup(subgroups[upper], subgroups[lower]) == true
    end
    covers = [Int[] for _ in 1:node_count]
    for upper in 1:node_count, lower in 1:node_count
        contains[upper, lower] || continue
        has_middle = any(middle -> contains[upper, middle] && contains[middle, lower], 1:node_count)
        has_middle || push!(covers[upper], lower)
    end
    for children in covers
        sort!(children; by=index -> (-subgroup_orders[index], index))
    end
    lines = ["All $node_count subgroups shown.", "Tree-style Hasse graph (branches point down to maximal proper subgroups):"]
    append_lattice_tree!(lines, node_count, "", "", labels, subgroup_orders, covers, Set{Int}())
    push!(lines, "Legend: * means normal in G, repeated H-numbers mean shared lattice nodes.")
    return join(lines, "\n")
end

function subgroup_lattice_entry(group, order::BigInt; full::Bool)
    order_limit = full ? FULL_LATTICE_ORDER_LIMIT : DEFAULT_LATTICE_ORDER_LIMIT
    node_limit = full ? FULL_LATTICE_NODE_LIMIT : DEFAULT_LATTICE_NODE_LIMIT
    if order > order_limit
        return AnalysisEntry("Diagram", :skipped, "", "subgroup lattices are limited to group order ≤ $order_limit" * (full ? "" : " (use --full for the higher limit)"))
    end
    try
        return AnalysisEntry("Diagram", :ok, subgroup_lattice_ascii(group, node_limit))
    catch err
        if err isa LatticeSizeLimit
            return AnalysisEntry("Diagram", :skipped, "", "the lattice has $(err.count) subgroups, and this mode displays at most $(err.limit)")
        end
        return safe_entry("Diagram", () -> throw(err))
    end
end

function analyze_group(spec::Group; full::Bool=false)
    group = construct_group(spec)
    G = GAP.Globals
    order = BigInt(G.Size(group))
    summary = AnalysisEntry[
        AnalysisEntry("Specification", :ok, spec.label),
        safe_entry("Backend", () -> "GAP " * String(G.GAPInfo.Version) * " via GAP.jl"),
        safe_entry("GAP representation", () -> group_representation(group)),
        safe_entry("Order", () -> string(order)),
        safe_entry("Prime factorization", () -> prime_factorization(order)),
        safe_entry("Structure description", () -> String(G.StructureDescription(group)); skip=(!full && order > DEFAULT_STRUCTURE_LIMIT) ? "potentially expensive above order $DEFAULT_STRUCTURE_LIMIT (use --full)" : nothing),
        safe_entry("Small Groups Library ID", () -> library_identifier(group, order); skip=order > LIBRARY_ID_LIMIT ? "library lookup is limited to order ≤ $LIBRARY_ID_LIMIT" : nothing),
        safe_entry("Generator count", () -> string(Int(G.Length(G.MinimalGeneratingSet(group)))); skip=(!full && order > DEFAULT_GENERATOR_LIMIT) ? "minimal generating sets may be expensive above order $DEFAULT_GENERATOR_LIMIT (use --full)" : nothing)
    ]
    properties = AnalysisEntry[
        safe_entry("Trivial", () -> gap_bool(G.IsTrivial(group))),
        safe_entry("Abelian", () -> gap_bool(G.IsAbelian(group))),
        safe_entry("Cyclic", () -> gap_bool(G.IsCyclic(group))),
        safe_entry("p-group", () -> gap_bool(G.IsPGroup(group))),
        safe_entry("Nilpotent", () -> gap_bool(G.IsNilpotentGroup(group))),
        safe_entry("Supersolvable", () -> gap_bool(G.IsSupersolvableGroup(group))),
        safe_entry("Solvable", () -> gap_bool(G.IsSolvableGroup(group))),
        safe_entry("Perfect", () -> gap_bool(G.IsPerfectGroup(group))),
        safe_entry("Simple", () -> gap_bool(G.IsSimpleGroup(group)))
    ]
    invariants = AnalysisEntry[
        safe_entry("Exponent", () -> string(BigInt(G.Exponent(group)))),
        applicable_entry("Prime (for p-group)", () -> G.IsPGroup(group), "not a p-group", () -> string(Int(G.PrimePGroup(group)))),
        safe_entry("Center order", () -> string(BigInt(G.Size(G.Center(group))))),
        safe_entry("Derived subgroup order", () -> string(BigInt(G.Size(G.DerivedSubgroup(group))))),
        safe_entry("Abelianization order", () -> string(order ÷ BigInt(G.Size(G.DerivedSubgroup(group))))),
        applicable_entry("Derived length", () -> G.IsSolvableGroup(group), "not defined here for a nonsolvable group", () -> string(Int(G.DerivedLength(group)))),
        applicable_entry("Nilpotency class", () -> G.IsNilpotentGroup(group), "group is not nilpotent", () -> string(Int(G.NilpotencyClassOfGroup(group)))),
        safe_entry("Frattini subgroup order", () -> string(BigInt(G.Size(G.FrattiniSubgroup(group))))),
        safe_entry("Composition factors (orders)", () -> composition_factor_orders(group); skip=order > (full ? FULL_COMPOSITION_LIMIT : DEFAULT_COMPOSITION_LIMIT) ? "composition series is capped at order $(full ? FULL_COMPOSITION_LIMIT : DEFAULT_COMPOSITION_LIMIT)" : nothing),
        safe_entry("Conjugacy class count", () -> string(Int(G.NrConjugacyClasses(group))); skip=(!full && order > DEFAULT_CLASS_LIMIT) ? "class enumeration may be expensive above order $DEFAULT_CLASS_LIMIT (use --full)" : nothing)
    ]
    sections = Pair{String,Vector{AnalysisEntry}}[
        "Summary" => summary,
        "Properties" => properties,
        "Invariants" => invariants,
        "Subgroup lattice" => [subgroup_lattice_entry(group, order; full=full)]
    ]
    if full
        element_skip = order > FULL_ELEMENT_LIMIT ? "full element enumeration is capped at order $FULL_ELEMENT_LIMIT" : nothing
        subgroup_skip = order > FULL_SUBGROUP_LIMIT ? "subgroup enumeration is capped at order $FULL_SUBGROUP_LIMIT" : nothing
        details = AnalysisEntry[
            safe_entry("Conjugacy class sizes", () -> class_data(group, :sizes); skip=element_skip),
            safe_entry("Class representative orders", () -> class_data(group, :orders); skip=element_skip),
            safe_entry("Element order distribution", () -> order_distribution(group); skip=element_skip),
            safe_entry("Subgroup conjugacy classes", () -> string(Int(G.Length(G.ConjugacyClassesSubgroups(group)))); skip=subgroup_skip),
            safe_entry("Normal subgroup count", () -> string(Int(G.Length(G.NormalSubgroups(group)))); skip=subgroup_skip)
        ]
        push!(sections, "Full analysis" => details)
    end
    return GroupReport(spec, sections, full)
end
