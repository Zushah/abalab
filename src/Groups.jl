struct SpecError <: Exception
    message::String
end

Base.showerror(io::IO, err::SpecError) = print(io, err.message)

function positive_int(text::AbstractString, what::AbstractString)
    value = tryparse(Int, text)
    value === nothing && throw(SpecError("$what must be an integer, got '$text'"))
    value > 0 || throw(SpecError("$what must be positive, got $value"))
    return value
end

function is_prime_power(n::Int)
    n > 1 || return false
    divisor = 2
    while divisor <= n ÷ divisor && n % divisor != 0
        divisor += divisor == 2 ? 1 : 2
    end
    divisor > n ÷ divisor && return true
    while n % divisor == 0
        n ÷= divisor
    end
    return n == 1
end

function match_one_int(text::String, patterns)
    for (kind, label, pattern) in patterns
        matched = match(pattern, text)
        if matched !== nothing
            number = only(filter(!isnothing, matched.captures))
            return (kind, label, number)
        end
    end
    return nothing
end

function positive_int_list(text::AbstractString, what::AbstractString; minimum::Int=1)
    parts = split(text, ','; keepempty=true)
    any(isempty, parts) && throw(SpecError("$what must be a comma-separated list of integers"))
    values = [positive_int(part, what) for part in parts]
    any(value -> value < minimum, values) && throw(SpecError("each $what value must be at least $minimum"))
    return values
end

function parse_group_spec(raw::AbstractString)
    source = strip(String(raw))
    isempty(source) && throw(SpecError("group specification cannot be empty"))
    gapmatch = match(r"^gap\s*:(.*)$"is, source)
    if gapmatch !== nothing
        expression = strip(gapmatch.captures[1])
        isempty(expression) && throw(SpecError("gap: requires a GAP group expression"))
        occursin(';', expression) && throw(SpecError("the GAP escape hatch accepts one expression, not statements (remove ';')"))
        return Group(source, :gap, "explicit GAP expression", Int[], expression)
    end
    compact = replace(lowercase(source), r"\s+" => "")
    abelian = match(r"^(?:ab|abelian)(?::([0-9,]+)|\(([0-9,]+)\))$", compact)
    if abelian !== nothing
        invariant_text = only(filter(!isnothing, abelian.captures))
        invariants = positive_int_list(invariant_text, "abelian invariant"; minimum=2)
        label = "finite abelian group " * join(("C$n" for n in invariants), " × ")
        return Group(source, :abelian, label, invariants, nothing)
    end
    matrix_families = Dict(
        "gl" => (:general_linear, "GL"),
        "sl" => (:special_linear, "SL"),
        "pgl" => (:projective_general_linear, "PGL"),
        "psl" => (:projective_special_linear, "PSL"),
        "sp" => (:symplectic, "Sp"),
        "su" => (:special_unitary, "SU"),
        "psu" => (:projective_special_unitary, "PSU"),
        "general-linear" => (:general_linear, "GL"),
        "special-linear" => (:special_linear, "SL"),
        "projective-general-linear" => (:projective_general_linear, "PGL"),
        "projective-special-linear" => (:projective_special_linear, "PSL"),
        "symplectic" => (:symplectic, "Sp"),
        "special-unitary" => (:special_unitary, "SU"),
        "projective-special-unitary" => (:projective_special_unitary, "PSU")
    )
    matrix = match(r"^([a-z-]+)(?::(\d+),(\d+)|\((\d+),(\d+)\))$", compact)
    if matrix !== nothing && haskey(matrix_families, matrix.captures[1])
        family, notation = matrix_families[matrix.captures[1]]
        numbers = filter(!isnothing, matrix.captures[2:end])
        dimension = positive_int(numbers[1], "$notation dimension")
        field_order = positive_int(numbers[2], "$notation field order")
        is_prime_power(field_order) || throw(SpecError("$notation field order must be a prime power"))
        family == :symplectic && isodd(dimension) && throw(SpecError("Sp dimension must be even"))
        return Group(source, family, "$notation($dimension, $field_order)", [dimension, field_order], nothing)
    end
    mathieu = match(r"^(?:m(11|12|22|23|24)|mathieu:(11|12|22|23|24)|mathieu\((11|12|22|23|24)\))$", compact)
    if mathieu !== nothing
        degree = positive_int(only(filter(!isnothing, mathieu.captures)), "Mathieu group degree")
        return Group(source, :mathieu, "Mathieu group M$degree", [degree], nothing)
    end
    patterns = (
        (:cyclic, "cyclic group", r"^c(\d+)$"),
        (:cyclic, "cyclic group", r"^cyclic(?::(\d+)|\((\d+)\))$"),
        (:symmetric, "symmetric group", r"^s(\d+)$"),
        (:symmetric, "symmetric group", r"^symmetric(?::(\d+)|\((\d+)\))$"),
        (:alternating, "alternating group", r"^a(\d+)$"),
        (:alternating, "alternating group", r"^alternating(?::(\d+)|\((\d+)\))$"),
        (:dihedral, "dihedral group", r"^d(\d+)$"),
        (:dihedral, "dihedral group", r"^dihedral(?::(\d+)|\((\d+)\))$"),
        (:quaternion, "generalized quaternion group", r"^q(\d+)$"),
        (:quaternion, "generalized quaternion group", r"^quaternion(?::(\d+)|\((\d+)\))$"),
        (:elementary_abelian, "elementary abelian group", r"^e(\d+)$"),
        (:elementary_abelian, "elementary abelian group", r"^elementary-?abelian(?::(\d+)|\((\d+)\))$")
    )
    parsed = match_one_int(compact, patterns)
    if parsed !== nothing
        kind, base_label, number_text = parsed
        n = positive_int(number_text, base_label * " parameter")
        kind == :dihedral && n > typemax(Int) ÷ 2 && throw(SpecError("dihedral polygon size is too large"))
        kind == :dihedral && n < 2 && throw(SpecError("a dihedral group needs at least 2 polygon vertices"))
        kind == :quaternion && (n < 8 || !ispow2(n)) && throw(SpecError("a generalized quaternion group order must be a power of 2 at least 8"))
        kind == :elementary_abelian && !is_prime_power(n) && throw(SpecError("an elementary abelian group order must be a prime power"))
        label = kind == :dihedral ? "dihedral group D$n (order $(2n))" : "$base_label $n"
        return Group(source, kind, label, [n], nothing)
    end
    small = match(r"^(?:small|smallgroup)(?::(\d+),(\d+)|\((\d+),(\d+)\))$"i, compact)
    if small !== nothing
        captures = filter(!isnothing, small.captures)
        order = positive_int(captures[1], "SmallGroup order")
        identifier = positive_int(captures[2], "SmallGroup identifier")
        return Group(source, :small, "SmallGroup($order, $identifier)", [order, identifier], nothing)
    end
    factors = split(compact, r"[x×]"; keepempty=true)
    if length(factors) > 1
        any(isempty, factors) && throw(SpecError("direct products need a group on each side of 'x'"))
        components = [parse_group_spec(factor) for factor in factors]
        if all(component -> component.kind == :cyclic, components)
            orders = [only(component.parameters) for component in components]
            return Group(source, :cyclic_product, join(("C$n" for n in orders), " × "), orders, nothing)
        end
        return Group(source, :direct_product, join((component.label for component in components), " × "), Int[], nothing)
    end
    throw(SpecError("unrecognized group specification '$source' (run abalab --help for syntax)"))
end

function construct_group(spec::Group)
    G = GAP.Globals
    n = isempty(spec.parameters) ? 0 : spec.parameters[1]
    group = if spec.kind == :cyclic
        G.CyclicGroup(n)
    elseif spec.kind == :symmetric
        G.SymmetricGroup(n)
    elseif spec.kind == :alternating
        G.AlternatingGroup(n)
    elseif spec.kind == :dihedral
        G.DihedralGroup(2n)
    elseif spec.kind == :quaternion
        G.QuaternionGroup(n)
    elseif spec.kind == :elementary_abelian
        G.ElementaryAbelianGroup(n)
    elseif spec.kind == :abelian
        G.AbelianGroup(GAP.GapObj(spec.parameters))
    elseif spec.kind == :general_linear
        G.GeneralLinearGroup(spec.parameters...)
    elseif spec.kind == :special_linear
        G.SpecialLinearGroup(spec.parameters...)
    elseif spec.kind == :projective_general_linear
        G.ProjectiveGeneralLinearGroup(spec.parameters...)
    elseif spec.kind == :projective_special_linear
        G.ProjectiveSpecialLinearGroup(spec.parameters...)
    elseif spec.kind == :symplectic
        G.SymplecticGroup(spec.parameters...)
    elseif spec.kind == :special_unitary
        G.SpecialUnitaryGroup(spec.parameters...)
    elseif spec.kind == :projective_special_unitary
        G.ProjectiveSpecialUnitaryGroup(spec.parameters...)
    elseif spec.kind == :mathieu
        G.MathieuGroup(n)
    elseif spec.kind == :small
        G.SmallGroup(spec.parameters[1], spec.parameters[2])
    elseif spec.kind == :cyclic_product
        groups = [G.CyclicGroup(order) for order in spec.parameters]
        foldl(G.DirectProduct, groups)
    elseif spec.kind == :direct_product
        factors = split(replace(spec.source, r"\s+" => ""), r"[x×]")
        groups = [construct_group(parse_group_spec(factor)) for factor in factors]
        foldl(G.DirectProduct, groups)
    elseif spec.kind == :gap
        GAP.evalstr("(" * something(spec.expression) * ")")
    else
        error("internal error: unsupported group kind $(spec.kind)")
    end
    G.IsGroup(group) == true || throw(SpecError("the specification did not produce a GAP group"))
    G.IsFinite(group) == true || throw(SpecError("Abalab only analyzes finite groups"))
    return group
end
