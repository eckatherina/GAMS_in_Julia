using Pkg
Pkg.activate(".")
Pkg.instantiate()

using MPSGE
using DataFrames
using XLSX
using DelimitedFiles
using Random

import DataStructures: DefaultDict

# ==========
# Load Data
# ==========

begin

    g_path = "inc/g21ne.inc"
    s_path = "inc/s21ne.inc"

    file_content = read(g_path, String)

    goods = Symbol[]
    for line in split(file_content, '\n')
        if !isempty(line)
            # Extract the first word (the goods identifier)
            identifier = split(line)[1]
            if startswith(identifier, "g")
                push!(goods, Symbol(identifier))
            end
        end
    end

    gas = [:ggas]
    cru = [:gcru]
    ele = [:gele]
    ff = [:ggas, :gcru, :gcke, :goil, :ggts]
    xe = [:gcol, :ggas, :gcru]

    xru = [:gfmt]
    pwg = [:gfmt]

    file_content = read(s_path, String)

    industries = Symbol[]
    for line in split(file_content, '\n')
        if !isempty(line)
            # Extract the first word (the goods identifier)
            identifier = split(line)[1]
            if startswith(identifier, "s")
                push!(industries, Symbol(identifier))
            end
        end
    end

    sgas = [:sgas]
    scru = [:scru]
    sele = [:sele]
    factors = [:LAB, :CAP]
    lab = [:LAB]
    cap = [:CAP]
    mrgs = [:TRN, :TRD]
    etaz = Dict(element => 2 for element in goods)
    thetass = Dict(element => 0 for element in industries)
    ssk = Dict(element => 0 for element in industries)
    mkt = [:y, :c, :i, :g]

end


function dataframe_to_dict(df; key_columns=names(df, x->x != names(df)[end]), value_column=names(df)[end])

    out = DefaultDict(0)

    for row in eachrow(df)
        key_tuple = Symbol.(Tuple(row[key_columns]))
        value = row[value_column]
        if value!=0
            out[key_tuple...] = value
        end
    end

    return out

end

function load_excel_data(filename; infer_eltypes=true)
    """
    Load all sheets from Excel file into a structured dictionary.
    """
    xf = XLSX.readxlsx(filename)
    sheets = XLSX.sheetnames(xf)
    
    data_dict = Dict{Symbol, Any}()
    
    for sheet in sheets
        try
            df = DataFrame(XLSX.readtable(filename, string(sheet), infer_eltypes=infer_eltypes))
            data_dict[Symbol(sheet)] = dataframe_to_dict(df)
            println("✓ Loaded sheet: $sheet")
        catch e
            @warn "Could not load sheet $sheet: $e"
            data_dict[Symbol(sheet)] = nothing
        end
    end
    
    return data_dict
end


data = load_excel_data("02to_check.xlsx")


# Accounting for export restraints
#trst = 0 
#elic_acct = 0

# Define Export prices
lem = 1 
idm = 1
gdm = 1 
bopm = 1 
gr = 0
Random.seed!(0)



# ==================
# Model
# ==================

begin

    m = MPSGEModel()

    # Singletons
    bopdef = data[:bopdef][:bopdef]
    c0 = data[:c0][:c0]
    g0 = data[:g0][:g0]
    i0 = data[:i0][:i0]

    a0 = data[:a0]
    d0 = data[:d0]
    dep0 = data[:dep0]
    e0 = data[:e0]
    fd0 = data[:fd0]
    fe0 = data[:fe0]
    id0 = data[:id0]
    m0 = data[:m0]
    md0 = data[:md0]
    pc0 = data[:pc0]
    pg0 = data[:pg0]
    pi0 = data[:pi0]
    rtm0 = data[:rtm0]
    rtmd0 = data[:rtmd0]
    rtmd0_d = data[:rtmd0_d]
    rtmd0_m = data[:rtmd0_m]
    s0 = data[:s0]
    sy = data[:sy]
    t = data[:t]
    tf = data[:tf]
    ty = data[:ty]
    x0 = data[:x0]
    y0 = data[:y0]
    z0 = data[:z0]

    # ------------- Define Export prices ------------- #

    @parameters(m, begin
        pw[j = goods],       1
        gFi_mult[j = goods], 1
        sfm[i = industries], 1
        lem,  1
        idm,  1
        gdm,  1
        bopm, 1
    end)

    @sectors(m, begin
        cd,                          (description = "Consumer demand",)
        id,                          (description = "Inv demand",)
        gd,                          (description = "Gov demand",)
        y[i = industries],           (description = "Production",)
        z[j = goods],                (description = "Supply function (CET aggregation)",)
        x[j = goods],                (description = "Export",)
        a[j = goods, MKT = mkt],     (description = "Armington demand (CES aggregation)",)
        rtm[MRGS = mrgs, j = goods], (description = "Trade and transport margins",)
    end)

    @commodities(m, begin
        pcd,                        (description = "Price index for consumer demand",)
        pid,                        (description = "Price index for investment demand",)
        pgd,                        (description = "Price index for government demand",)
        py[j = goods],              (description = "py(j)",)
        px[j = goods],              (description = "Export market",)
        pa[j = goods, MKT = mkt],   (description = "Armington aggregation price indices",)
        pf_cap,                     (description = "Factor price capital",)
        pf_lab,                     (description = "Factor price labor",)
        pm[MRGS = mrgs, j = goods], (description = "Retail and transport margins",)
        pd[j = goods],              (description = "Domestic supply price index",)
        pfx,                        (description = "Price index of foreign exchange",)
    end)

    @consumers(m, begin
        ra, (description = "Representative agent",)
    end)

    # Production with intermediate demand
    @production(m, y[i = industries], [s = 0, t = 0, va => s = 1, tl[j = goods] => s = 0], begin
        @output(py[j=goods],           y0[i, j],        t,     taxes=[Tax(ra, ty[i]), Tax(ra, -sy[i])])
        @input(pa[j=goods, :y],        id0[j, i],       tl[j], taxes=[Tax(ra, t[j, i])])
        @input(pm[MRGS=mrgs, j=goods], md0[MRGS, j, i], tl[j], taxes=[Tax(ra, t[j, i])])
        @input(pf_cap,                 fd0[:CAP, i],    va)
        @input(pf_lab,                 fd0[:LAB, i],    va,    taxes=[Tax(ra, tf[:LAB, i])], reference_price = (1 + tf[:LAB, i]))
    end)

    # Retail and trade margins
    @production(m, rtm[MRGS = mrgs, j = goods], [s = 0, t = 0], begin
        @output(pm[MRGS, j], rtm0[MRGS, j],                          t)
        @input(py[jj=goods], rtmd0_d[jj, MRGS, j],                   s)
        @input(pfx,          sum(rtmd0_m[jj, MRGS, j] for jj∈goods), s)
    end)

    # Allocation of domestic output to domestic and export markets 
    #@production(m, z[j = goods], [s = 0, t = etaz[j]], begin
    @production(m, z[j = goods], [s = 0, t = 2], begin
        @output(px[j], x0[j],                       t)
        @output(pd[j], sum(d0[j, MKT] for MKT∈mkt), t)
        @input(py[j],  z0[j],                       s)
        @input(pfx,    m0[j, :x],                   s)
    end)

    # Export 
    @production(m, x[j = goods], [s = 0, t = 0], begin
        @output(pfx,             pw[j] * e0[j],    t)
        @input(px[j],            x0[j],            s, taxes=[Tax(ra, t[j, :x])])
        @input(pm[MRGS=mrgs, j], md0[MRGS, j, :x], s, taxes=[Tax(ra, t[j, :x])])
    end) 

    # Armington aggregation
    @production(m, a[j = intersect(goods, goods), MKT = mkt], [s = 4, t = 0], begin
        @output(pa[j, MKT], a0[j, MKT], t)
        @input(pd[j],       d0[j, MKT], s)
        @input(pfx,         m0[j, MKT], s)
    end)

    # Consumer demand
    @production(m, cd, [s = 1, t = 0, tl[j = goods] => s = 0], begin
        @output(pcd,                       c0,               t)
        @input(pa[j = goods, :c],          a0[j, :c],        tl[j], taxes=[Tax(ra, t[j, :c])], reference_price = pc0[j])
        @input(pm[MRGS = mrgs, j = goods], md0[MRGS, j, :c], tl[j], taxes=[Tax(ra, t[j, :c])], reference_price = pc0[j])
    end)

    # Investment demand
    @production(m, id, [s = 1, t = 0, tl[j = goods] => s = 0], begin
        @output(pid,                   i0,                      t)
        @input(pa[j=goods, :i],        a0[j, :i] * gFi_mult[j], tl[j], taxes=[Tax(ra, t[j, :i])], reference_price = pi0[j])
        @input(pm[MRGS=mrgs, j=goods], md0[MRGS, j, :i],        tl[j], taxes=[Tax(ra, t[j, :i])], reference_price = pi0[j])
    end)

    # Government demand
    @production(m, gd, [s = 1, t = 0, tl[j = goods] => s = 0], begin
        @output(pgd,                   g0,               t)
        @input(pa[j=goods, :g],        a0[j, :g],        tl[j], taxes=[Tax(ra, t[j, :g])], reference_price = pg0[j])
        @input(pm[MRGS=mrgs, j=goods], md0[MRGS, j, :g], tl[j], taxes=[Tax(ra, t[j, :g])], reference_price = pg0[j])
    end)

    # Representative agent demand
    @demand(m, ra, begin
        @final_demand(pcd,      c0)
        @endowment(pid,         (-1) * i0 * idm)
        @endowment(pgd,         (-1) * g0 * gdm)
        @endowment(py[j=goods], s0[j])
        @endowment(pfx,         bopdef * bopm)
        @endowment(pf_cap,      sum(fd0[:CAP, i] for i∈industries))
        @endowment(pf_lab,      sum(fd0[:LAB, i] * lem for i∈industries))
    end);

end



fix(pcd, 1)
#solve!(m)
solve!(m, cumulative_iteration_limit = 10_000)

df = generate_report(m)

df |>
    x -> sort(x, :margin)



