const HELP_TEXT = """
Abalab 0.1.0

Usage:
  abalab [--full] GROUP
  abalab [--full] --gap EXPRESSION
  abalab --help | --version

Common groups syntax:
  C8, cyclic:8                  cyclic group of order 8
  S4, symmetric:4               symmetric group on 4 points
  A5, alternating:5             alternating group on 5 points
  D6, dihedral:6                symmetries of a hexagon
  Q8, quaternion:8              generalized quaternion group of order 8
  E8, elementary-abelian:8      elementary abelian group of prime-power order
  abelian:4,2                   finite abelian group C4 × C2
  C4xC2                         direct product of cyclic groups
  S3xC2                         direct product of any supported groups
  small:8,3                     GAP SmallGroup(8, 3)
  GL(2,3), SL(2,3)              general/special linear group over GF(3)
  PGL(2,3), PSL(2,7)            projective general/special linear group
  Sp(4,2), SU(3,2), PSU(3,3)    symplectic and (projective) special unitary groups
  M11, mathieu:24               one of M11, M12, M22, M23, or M24

Escape hatch for directly inputting GAP expressions:
  --gap 'Group((1,2,3),(1,2))'
or:
  'gap:Group((1,2,3),(1,2))'

The GAP form accepts one expression that must evaluate to a finite group.

Every report includes a bounded tree-style plaintext subgroup lattice. --full raises its
order and node limits and enables additional element/class/subgroup detail.

Expensive results beyond safety limits are reported as skipped instead of
silently disappearing.

Interactive reports show one in-place running timer and end with their total
wall-clock duration.
"""

struct CLIError <: Exception
    message::String
end
Base.showerror(io::IO, err::CLIError) = print(io, err.message)

mutable struct StatusIndicator
    io::IO
    process::Union{Nothing,Base.Process}
    task::Union{Nothing,Task}
    stopped::Base.RefValue{Bool}
    visible::Bool
end

running_status_text(seconds::Integer) = "Running... ($seconds seconds)"
done_status_text(seconds::Real) = "Done. ($(round(seconds; digits=2)) seconds)"

const STATUS_SHELL_SCRIPT = raw"""
seconds=1
while sleep 1; do
    printf '\r\033[2KRunning... (%s seconds)' "$seconds"
    seconds=$((seconds + 1))
done
"""

function start_status(io::IO; enabled::Bool=io isa Base.TTY)
    stopped = Ref(false)
    start_ns = time_ns()
    indicator = StatusIndicator(io, nothing, nothing, stopped, enabled)
    enabled || return indicator

    print(io, '\r', "\e[2K", running_status_text(0))
    flush(io)
    if Sys.isunix() && isfile("/bin/sh")
        try
            command = Cmd(["/bin/sh", "-c", STATUS_SHELL_SCRIPT])
            indicator.process = run(pipeline(command; stdout=io, stderr=devnull); wait=false)
            return indicator
        catch
            # Fall through to the portable cooperative-task implementation.
        end
    end
    indicator.task = @async begin
        seconds = 1
        while !stopped[]
            sleep(0.1)
            stopped[] && break
            if seconds <= floor(Int, (time_ns() - start_ns) / 1.0e9)
                print(io, '\r', "\e[2K", running_status_text(seconds))
                flush(io)
                seconds += 1
            end
        end
    end
    return indicator
end

function stop_status(indicator::StatusIndicator)
    indicator.visible || return nothing
    indicator.visible = false
    indicator.stopped[] = true
    if indicator.process !== nothing
        try
            kill(indicator.process)
        catch
        end
        try
            wait(indicator.process)
        catch
        end
    elseif indicator.task !== nothing
        try
            wait(indicator.task)
        catch
        end
    end
    print(indicator.io, '\r', "\e[2K")
    flush(indicator.io)
    return nothing
end

function concise_error(err)
    message = sprint(showerror, err; context=:compact => true)
    message = strip(first(split(message, '\n'; limit=2)))
    return length(message) > 240 ? first(message, 237) * "..." : message
end

function parse_cli(args::AbstractVector{<:AbstractString})
    full = false
    group_arg = nothing
    i = 1
    while i <= length(args)
        arg = String(args[i])
        if arg == "--full"
            full && throw(CLIError("--full was supplied more than once"))
            full = true
        elseif arg == "--gap"
            i == length(args) && throw(CLIError("--gap requires an expression"))
            group_arg === nothing || throw(CLIError("specify exactly one group"))
            i += 1
            group_arg = "gap:" * String(args[i])
        elseif startswith(arg, "-")
            throw(CLIError("unknown option '$arg'"))
        else
            group_arg === nothing || throw(CLIError("specify exactly one group"))
            group_arg = arg
        end
        i += 1
    end
    group_arg === nothing && throw(CLIError("missing GROUP argument"))
    return (spec=parse_group_spec(group_arg), full=full)
end

function main(args::AbstractVector{<:AbstractString}=ARGS; stdout::IO=stdout, stderr::IO=stderr)
    if any(arg -> arg in ("-h", "--help"), args)
        length(args) == 1 || (println(stderr, "abalab: --help cannot be combined with other arguments"); return 2)
        print(stdout, HELP_TEXT)
        return 0
    elseif any(==("--version"), args)
        length(args) == 1 || (println(stderr, "abalab: --version cannot be combined with other arguments"); return 2)
        println(stdout, "abalab ", ABALAB_VERSION)
        return 0
    end
    status = nothing
    started = time_ns()
    try
        options = parse_cli(args)
        started = time_ns()
        status_io = stdout isa Base.TTY ? stdout : stderr
        status = start_status(status_io;
                              enabled=stdout isa Base.TTY || stderr isa Base.TTY)
        report = analyze_group(options.spec; full=options.full)
        stop_status(status)
        render_report(stdout, report)
        println(stdout)
        println(stdout, done_status_text((time_ns() - started) / 1.0e9))
        flush(stdout)
        return 0
    catch err
        status === nothing || stop_status(status)
        if err isa CLIError || err isa SpecError
            println(stderr, "abalab: ", sprint(showerror, err))
            println(stderr, "Try 'abalab --help' for usage.")
            return 2
        end
        println(stderr, "abalab: GAP could not analyze this group: ", concise_error(err))
        return 1
    end
end
