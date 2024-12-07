using Abalab
using GAP
using Test

entry(report, section, label) = only(e for e in only(p.second for p in report.sections if p.first == section) if e.label == label)

@testset "Group parser" begin
    @test parse_group_spec("C8").kind == :cyclic
    @test parse_group_spec("symmetric:4").parameters == [4]
    @test parse_group_spec("A5").kind == :alternating
    @test parse_group_spec("D6").label == "dihedral group D6 (order 12)"
    @test parse_group_spec("C4xC2").parameters == [4, 2]
    @test parse_group_spec("small:8,3").parameters == [8, 3]
    @test parse_group_spec("gap: Group((1,2,3))").kind == :gap
    @test parse_group_spec("cyclic(8)").parameters == [8]
    @test parse_group_spec("abelian:4,2").kind == :abelian
    @test parse_group_spec("GL(2,3)").parameters == [2, 3]
    @test parse_group_spec("projective-special-linear:2,7").kind == :projective_special_linear
    @test parse_group_spec("Sp(4,2)").kind == :symplectic
    @test parse_group_spec("M11").kind == :mathieu
    @test parse_group_spec("S3xC2").kind == :direct_product
    @test_throws Exception parse_group_spec("E12")
    @test_throws Exception parse_group_spec("Q12")
    @test_throws Exception parse_group_spec("GL(2,6)")
    @test_throws Exception parse_group_spec("Sp(3,2)")
    @test_throws Exception parse_group_spec("M13")
    @test_throws Exception parse_group_spec("abelian:4,1")
    @test_throws Exception parse_group_spec("cyclic(8")
    @test_throws Exception parse_group_spec("small:8,3)")
    @test_throws Exception parse_group_spec("unknown")
    order(text) = BigInt(GAP.Globals.Size(construct_group(parse_group_spec(text))))
    @test order("abelian:4,2") == 8
    @test order("GL(2,3)") == 48
    @test order("SL(2,3)") == 24
    @test order("PGL(2,3)") == 24
    @test order("PSL(2,7)") == 168
    @test order("Sp(4,2)") == 720
    @test order("SU(3,2)") == 216
    @test order("PSU(3,3)") == 6048
    @test order("M11") == 7920
    @test order("S3xC2") == 12
end

@testset "Mathematical analysis" begin
    c8 = analyze_group(parse_group_spec("C8"))
    @test entry(c8, "Summary", "Order").value == "8"
    @test entry(c8, "Properties", "Cyclic").value == "yes"
    @test entry(c8, "Invariants", "Exponent").value == "8"
    @test entry(c8, "Invariants", "Derived subgroup order").value == "1"
    s3 = analyze_group(parse_group_spec("S3"))
    @test entry(s3, "Summary", "Order").value == "6"
    @test entry(s3, "Summary", "Prime factorization").value == "2 × 3"
    @test entry(s3, "Summary", "Small Groups Library ID").value == "[6, 1]"
    @test entry(s3, "Properties", "Abelian").value == "no"
    @test entry(s3, "Properties", "Solvable").value == "yes"
    @test entry(s3, "Invariants", "Center order").value == "1"
    @test entry(s3, "Invariants", "Derived length").value == "2"
    @test entry(s3, "Invariants", "Nilpotency class").status == :unavailable
    @test entry(s3, "Invariants", "Composition factors (orders)").value == "2, 3 (composition length 2)"
    @test entry(s3, "Invariants", "Conjugacy class count").value == "3"
    @test all(item.status != :error for section in s3.sections for item in section.second)
    a5 = analyze_group(parse_group_spec("A5"))
    @test entry(a5, "Summary", "Order").value == "60"
    @test entry(a5, "Properties", "Simple").value == "yes"
    @test entry(a5, "Properties", "Solvable").value == "no"
    @test entry(a5, "Invariants", "Derived length").status == :unavailable
    expr = analyze_group(parse_group_spec("gap:Group((1,2,3))"))
    @test entry(expr, "Summary", "Order").value == "3"
end


@testset "Default analysis" begin
    c100001 = analyze_group(parse_group_spec("C100001"))
    @test entry(c100001, "Summary", "Structure description").status == :skipped
    @test entry(c100001, "Summary", "Generator count").status == :skipped
    @test entry(c100001, "Invariants", "Conjugacy class count").status == :skipped
    @test entry(c100001, "Subgroup lattice", "Diagram").status == :skipped
    @test all(item.status != :error for section in c100001.sections for item in section.second)
    s3 = analyze_group(parse_group_spec("S3"))
    lattice = entry(s3, "Subgroup lattice", "Diagram")
    @test lattice.status == :ok
    @test occursin("All 6 subgroups shown", lattice.value)
    @test occursin("Tree-style Hasse graph", lattice.value)
    @test occursin("H6=S3* [order 6]", lattice.value)
    @test occursin("├── H5=C3* [order 3]", lattice.value)
    @test occursin("│   └── H1=1* [order 1]", lattice.value)
    @test occursin("H1=1* [order 1] [shared]", lattice.value)
    @test count(line -> occursin("──", line), split(lattice.value, '\n')) == 8
    @test !occursin("Cover relations", lattice.value)
    c100 = analyze_group(parse_group_spec("C100"))
    c100full = analyze_group(parse_group_spec("C100"); full=true)
    @test entry(c100, "Subgroup lattice", "Diagram").status == :skipped
    @test entry(c100full, "Subgroup lattice", "Diagram").status == :ok
end

@testset "Full analysis" begin
    c4 = analyze_group(parse_group_spec("C4"); full=true)
    @test entry(c4, "Full analysis", "Element order distribution").value == "1→1, 2→1, 4→2"
    output = render_report(c4)
    @test startswith(output, "Abalab 0.1.0")
    @test occursin("Full analysis", output)
    @test occursin("Subgroup lattice", output)
    @test occursin("Tree-style Hasse graph", output)
    @test occursin("└──", output)
    @test occursin("Specification", output)
end

@testset "CLI" begin
    @test Abalab.running_status_text(3) == "Running... (3 seconds)"
    @test Abalab.done_status_text(1.234) == "Done. (1.23 seconds)"

    out, err = IOBuffer(), IOBuffer()
    @test main(["--help"]; stdout=out, stderr=err) == 0
    @test occursin("Usage:", String(take!(out)))
    @test isempty(String(take!(err)))
    out, err = IOBuffer(), IOBuffer()
    @test main(["not-a-group"]; stdout=out, stderr=err) == 2
    @test occursin("unrecognized group specification", String(take!(err)))
    out, err = IOBuffer(), IOBuffer()
    @test main(["C3"]; stdout=out, stderr=err) == 0
    output = String(take!(out))
    @test occursin("Order", output)
    @test occursin(r"Done\. \([0-9.]+ seconds\)\n$", output)
    @test isempty(String(take!(err)))
    out, err = IOBuffer(), IOBuffer()
    @test main(["--gap", "42"]; stdout=out, stderr=err) == 2
    @test occursin("did not produce a GAP group", String(take!(err)))

    path, io = mktemp()
    indicator = Abalab.start_status(io; enabled=true)
    sleep(1.2)
    Abalab.stop_status(indicator)
    close(io)
    status_output = read(path, String)
    rm(path)
    @test occursin("Running... (0 seconds)", status_output)
    @test occursin("Running... (1 seconds)", status_output)
end
