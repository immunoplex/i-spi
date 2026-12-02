# =============================================================================
# reader_flow.R  —  11.10 Assay Import Refactor, Phase 2 (Option A)
# -----------------------------------------------------------------------------
# Registers the post-gating flow-cytometry format (FlowJo .xlsx) onto the assay
# import contract. Flow differs from bead/ELISA in two ways that the contract
# was designed to absorb:
#
#   1. The measured channel is the ISOTYPE, carried as `feature` in
#      assay_response_long; there is no per-well `antigen` column. But flow
#      binding is always to a real target (a whole virus/bacterium, e.g. "PT"),
#      so the antigen IS specified — in antigen_list (antigen_abbreviation),
#      one row per isotype sharing the single antigen. This reader threads that
#      antigen onto the standards/samples so curve_lookup records the real
#      antigen, and REFUSES a missing/blank/'__none__' antigen at validation.
#      `feature` comes from the response side (the shared assembler handles
#      this) and quality metric pct_agg is renamed to pctaggbeads.
#   2. One experiment per feature: exp_accession -> exp_accession_<feature>.
#      Flow overrides split_experiments() to fan the assembled frames out into
#      one commit unit per isotype, tagging that unit's antigen_list with the
#      feature so the (feature-required) antigen-family landing is satisfied.
#      This makes the feature EXPLICIT in the antigen_list column as well as the
#      experiment name (legacy flow encoded it only in the experiment name).
#      Unless opts$combine_experiment is FALSE, an ADDITIONAL unit landing all
#      features together (exp_accession -> exp_accessioncomb, truncated to the
#      15-char accession limit) is appended alongside the per-feature ones, so
#      multi-analyte/single-antigen tabs (std curve, dilution series) can see
#      every analyte at once without disturbing the per-feature experiments.
#
# Option A (wrap-then-lift): delegates parsing to existing functions (lift in
# Phase 4, then retire the source):
#   load_flowjo_file(), pivot_flowjo_long()   [flowjo_read_functions.R — RETIRE]
#   generate_flowjo_layout_template()         [generate_flowjo_layout_template.R — RETIRE]
# Delegated but staying (kept libraries):
#   import_layout_file(), check_sheet_names() [batch_layout_functions.R]
#   validate_batch_plate_metadata()           [plate_validator_functions.R]
#
# Depends on: assay_import_contract.R. Source AFTER the contract and kept
# libraries; during transition, after the flow parser files too.
#
# opts: project_id, study, experiment, user; feature_value, n_wells;
#       dilutions_ref (from parse_raw, for pipe-dilution resolution);
#       source_filepath (for the plate_id file_name).
# =============================================================================

`%||%` <- function(a, b) if (is.null(a)) b else a


# ---- Well-label geometry ----------------------------------------------------

# Split a well label ("A01", "a1", "P24") into row letter and column number.
.flow_well_parts <- function(wells) {
  w <- toupper(trimws(as.character(wells)))
  list(row = sub("^([A-Z]+).*$", "\\1", w),
       col = suppressWarnings(as.integer(sub("^[A-Z]+0*([0-9]+).*$", "\\1", w))))
}

# TRUE when the labels cannot be a 96-well plate (any row past H or column past
# 12), i.e. they are positions on FlowJo's combined 384-well read.
.flow_wells_are_384_grid <- function(wells) {
  p <- .flow_well_parts(wells)
  any(nchar(p$row) > 1L | p$row > "H", na.rm = TRUE) || any(p$col > 12L, na.rm = TRUE)
}

# "A01" -> "A1": the unpadded form the rest of the import uses for 96-well ids.
.flow_unpad_well <- function(wells) {
  p <- .flow_well_parts(wells)
  ifelse(is.na(p$col), as.character(wells), sprintf("%s%d", p$row, p$col))
}


# ---- Stage 1: raw -> preview + template seed --------------------------------

.flow_parse_raw <- function(files, opts) {
  # flow uploads a single workbook; accept the first file if a frame is passed
  path <- if (is.data.frame(files)) files$datapath[1] else
          if (is.list(files)) files$datapath else files
  src_name <- if (is.data.frame(files)) files$name[1] else basename(path)

  # FlowJo workbooks must carry a 'Sheet1' (data) and 'dilutions' tab. Detect a
  # non-FlowJo file (e.g. a Luminex/xPONENT/.rbx bead export whose data sheet is
  # analyte-named) and fail with an actionable message instead of a cryptic
  # "Sheet 'Sheet1' not found".
  present <- tryCatch(readxl::excel_sheets(path), error = function(e) character())
  if (!("Sheet1" %in% present) || !("dilutions" %in% present)) {
    stop(sprintf(
      paste0("This does not look like a FlowJo export. Found sheet(s): %s. ",
             "A FlowJo workbook needs a 'Sheet1' (data) and a 'dilutions' tab. ",
             "If this is a Luminex/bead file (xPONENT/.rbx), use the Bead Array tab."),
      paste(sprintf("'%s'", present), collapse = ", ")), call. = FALSE)
  }

  result    <- load_flowjo_file(path)
  flowjo_df <- result$flowjo_df
  dilutions <- result$dilutions

  # The "Sample" text's trailing "_<plate_number>" (e.g. "STD1_1".."STD1_4",
  # "10004-TP4_1") is a pure echo of which of the 4 subplates the well is on --
  # plate identity is already tracked via plate/plateid, so it carries no
  # information parse_sample_id() (above) hasn't already used. Left in, the
  # SAME standard/control/blank/sample looks like a different description on
  # every plate, multiplying the Standards Dilution Reference entries needed
  # (and the sample-shape groups) by the subplate count. Strip it here, after
  # parse_sample_id() has derived patientid/stype from the full original text,
  # so the identity the pre-processor sees is just "STD1", not "STD1_1".
  # Only strips an exact "_<that row's own plate_number>" suffix -- never a
  # guess -- so a row that doesn't carry this echo is left untouched.
  expected_suffix <- paste0("_", as.character(flowjo_df$plate_number))
  has_suffix <- endsWith(as.character(flowjo_df$Sample_ID), expected_suffix)
  if (any(!has_suffix, na.rm = TRUE))
    warning(sprintf(
      "flow: %d Sample_ID value(s) do not end in their own plate number ('_%s'); left unstripped.",
      sum(!has_suffix, na.rm = TRUE), "<plate_number>"), call. = FALSE)
  flowjo_df$Sample_ID[has_suffix] <- substr(
    flowjo_df$Sample_ID[has_suffix], 1L,
    nchar(flowjo_df$Sample_ID[has_suffix]) - nchar(expected_suffix[has_suffix]))

  flowjo_df$source_file     <- src_name
  flowjo_df$project_id      <- opts$project_id
  flowjo_df$study_name      <- opts$study
  flowjo_df$experiment_name <- opts$experiment %||% NA_character_

  # Globally-unique plate key (same formula build_flowjo_plate_id() uses later,
  # generate_flowjo_layout_template.R) so the well-inventory pre-processor's
  # plate_key doesn't collide across multiple uploaded files that each number
  # their subplates "plate_1".."plate_4".
  flowjo_df$plateid <- make_plateid(flowjo_df$source_file, flowjo_df$plate)

  # Each `plate` is a 96-well physical plate, but the "Sample" column embeds
  # the FULL 384-well-grid position ("A01".."P24") -- the raw layout of the
  # instrument's combined 384-well read, before FlowJo's 4-way subplate split.
  # Converting to the per-subplate 96-well label HERE, before the well
  # inventory is built, is what makes the plate-grid pre-processor see a
  # 96-well plate (8x12) instead of mistakenly inferring a 384-well plate
  # (16x24) from row letters up to "O"/"P" and odd/even columns up to 23/24.
  # build_flowjo_plates_map()/build_flowjo_assay_response_long() (generate_
  # flowjo_layout_template.R) no longer need to convert `well` themselves --
  # it already arrives in 96-well form.
  #
  # ONLY when the labels really are 384-grid positions. A native 96-well plate
  # already carries A01..H12; pushing those through the 384->96 mapping folds
  # rows A-H onto A-D and columns 1-12 onto 1-6, so four wells collide on every
  # position and the inventory keeps just the first (a quarter of the plate).
  flowjo_df$well <- if (.flow_wells_are_384_grid(flowjo_df$well))
    convert_384_to_96_well(flowjo_df$well) else .flow_unpad_well(flowjo_df$well)

  flowjo_long <- pivot_flowjo_long(flowjo_df, dilutions)

  # Seed for the generic "Standards Dilution Reference" step
  # (assay_std_reference_ui.R): the dilutions tab already has every Standard's
  # true dilution (STD1..STD12 etc, one value per patientid -- doesn't vary by
  # feature for this purpose, any one representative value is fine), so the
  # user shouldn't have to retype what's already in the file they just
  # uploaded. assay_import_module.R merges this into the persisted reference
  # right after parsing.
  std_reference_seed <- NULL
  if (all(c("stype", "patientid", "dilution_factor") %in% names(dilutions))) {
    s_dil <- dilutions[
      dilutions$stype == "S" & !is.na(dilutions$patientid) & !is.na(dilutions$dilution_factor),
      c("patientid", "dilution_factor"), drop = FALSE]
    if (nrow(s_dil)) {
      s_dil <- s_dil[!duplicated(trimws(as.character(s_dil$patientid))), , drop = FALSE]
      std_reference_seed <- data.frame(
        description = trimws(as.character(s_dil$patientid)),
        dilution    = suppressWarnings(as.numeric(s_dil$dilution_factor)),
        stringsAsFactors = FALSE)
      std_reference_seed <- std_reference_seed[
        is.finite(std_reference_seed$dilution) & std_reference_seed$dilution > 0, , drop = FALSE]
    }
  }

  list(
    preview        = flowjo_long,
    plate_metadata = NULL,
    template_seed  = list(
      flowjo_long         = flowjo_long,
      dilutions           = dilutions,
      source_filepath     = path,
      std_reference_seed  = std_reference_seed
    )
  )
}


# ---- Stage 1: seed -> downloadable .xlsx template ---------------------------

.flow_make_template <- function(seed, opts) {
  out  <- opts$output_file %||% tempfile(fileext = ".xlsx")
  feat <- substr(trimws(opts$feature_value %||% "MFI"), 1, 15)
  if (!nzchar(feat)) feat <- "MFI"

  fl <- seed$flowjo_long
  if (!is.null(opts$experiment)) fl$experiment_name <- opts$experiment

  generate_flowjo_layout_template(
    flowjo_long     = fl,
    dilutions       = seed$dilutions,
    project_id      = opts$project_id,
    study_name      = opts$study,
    experiment_name = opts$experiment,
    output_file     = out,
    source_filepath = seed$source_filepath,
    feature         = feat,
    n_wells         = opts$n_wells %||% 96,
    # Confirmed layout + bound description rules from the pre-processor. When
    # present these are authoritative for specimen_type/subject_id/timepoint/
    # groupa/groupb; dilution and source keep coming from the dilutions tab.
    resolved_wells      = opts$resolved_wells,
    description_ruleset = opts$description_ruleset,
    cascade_default     = opts$cascade_default
  )
  out
}


# ---- Stage 2: completed template -> sheets ----------------------------------

.flow_parse_layout <- function(file, opts) {
  path <- if (is.list(file)) file$datapath else file

  chk <- tryCatch(check_sheet_names(path, exact_match = FALSE),
                  error = function(e) list(valid = FALSE, message = conditionMessage(e)))
  if (isFALSE(chk$valid))
    return(structure(list(), parse_error = chk$message %||% "invalid sheet names"))

  all <- import_layout_file(path)
  if (!isTRUE(all$success))
    return(structure(list(), parse_error = paste(all$messages, collapse = "; ")))

  sheets   <- all$data
  required <- c("plates_map", "plate_id", "antigen_list", "assay_response_long")
  if (!all(required %in% names(sheets)))
    return(structure(list(), parse_error = paste(
      "missing required sheets:",
      paste(setdiff(required, names(sheets)), collapse = ", "))))

  if (!is.null(sheets[["plates_map"]]) && !"project_id" %in% names(sheets[["plates_map"]]))
    sheets[["plates_map"]]$project_id <- opts$project_id
  if (!is.null(sheets[["plate_id"]]) && !"project_id" %in% names(sheets[["plate_id"]]))
    sheets[["plate_id"]]$project_id <- opts$project_id
  sheets
}


# ---- Stage 2: validation ----------------------------------------------------

.flow_validate_sheets <- function(sheets, opts = list()) {
  if (!length(sheets)) {
    pe <- attr(sheets, "parse_error")
    return(data.frame(sheet = "layout_file", severity = "error",
                      column = NA_character_,
                      message = pe %||% "layout file could not be read",
                      stringsAsFactors = FALSE))
  }

  base  <- validate_layout_sheets(sheets, opts)
  extra <- list(base)

  pid <- sheets[["plate_id"]]
  if (!is.null(pid) && nrow(pid)) {
    mres <- tryCatch(
      validate_batch_plate_metadata(plate_metadata = pid, plate_id_data = pid),
      error = function(e) list(is_valid = FALSE, messages = conditionMessage(e)))
    if (is.null(mres$messages) && !is.null(mres$message)) mres$messages <- mres$message
    if (is.null(mres$warnings)) mres$warnings <- character()
    mres$messages <- if (isTRUE(mres$is_valid)) character()
                     else if (is.null(mres$messages)) "metadata invalid" else mres$messages
    extra[[length(extra) + 1L]] <- ai_bridge_result(mres, "plate_id")
  }

  ares <- ai_validate_assay_response(sheets[["assay_response_long"]],
                                     sheets[["antigen_list"]], sheets[["plates_map"]])
  extra[[length(extra) + 1L]] <- ai_bridge_result(ares, "assay_response_long")

  # Flow-specific: binding is always to a real target, so an antigen MUST be
  # specified — refuse blank / '__none__'. (curve_lookup would otherwise default
  # antigen to '__none__', which we do not allow for flow.)
  al <- sheets[["antigen_list"]]
  ag_col <- if (!is.null(al) && "antigen_abbreviation" %in% names(al)) "antigen_abbreviation"
            else if (!is.null(al) && "antigen" %in% names(al)) "antigen" else NA_character_
  vals <- if (!is.na(ag_col)) as.character(al[[ag_col]]) else character()
  bad  <- is.na(vals) | !nzchar(trimws(vals)) | tolower(trimws(vals)) == tolower(AI_TEXT_WILDCARD)
  if (!length(vals) || any(bad))
    extra[[length(extra) + 1L]] <- data.frame(
      sheet = "antigen_list", severity = "error",
      column = if (is.na(ag_col)) "antigen_abbreviation" else ag_col,
      message = "flow antigen must be specified (whole-virus/bacterium target); blank or '__none__' is not allowed",
      stringsAsFactors = FALSE)

  do.call(rbind, extra)
}


# ---- Assemble (shared + flow steps) -----------------------------------------

.flow_assemble <- function(sheets, scope, opts = list()) {
  arl <- sheets[["assay_response_long"]]
  if (!is.null(arl) && "pct_agg" %in% names(arl))
    names(arl)[names(arl) == "pct_agg"] <- "pctaggbeads"
  sheets[["assay_response_long"]] <- arl

  frames <- assemble_upload_frames(
    sheets, scope, modifyList(opts, list(subject_merge = TRUE)))

  # flow pipe-dilution resolution on samples + controls
  frames$samples  <- .flow_resolve_dilution(frames$samples,  opts$dilutions_ref)
  frames$controls <- .flow_resolve_dilution(frames$controls, opts$dilutions_ref)

  # stash the base experiment so split_experiments() can build exp_<feature>
  attr(frames, "base_experiment")     <- scope$experiment
  attr(frames, "combine_experiment")  <- isTRUE(opts$combine_experiment)
  frames
}

# resolve a pipe-separated dilution (e.g. "500|1000") to one numeric per row,
# preferring a (feature, stype) lookup in the dilutions reference; else the first
# value. Ported from flowjo_reader.R resolve_feature_dilution().
.flow_resolve_dilution <- function(df, dil_ref) {
  if (is.null(df) || !nrow(df) || !"dilution" %in% names(df)) return(df)
  if (!any(grepl("|", as.character(df$dilution), fixed = TRUE), na.rm = TRUE)) return(df)
  if (!is.null(dil_ref) && all(c("feature", "stype") %in% names(df)) &&
      all(c("antibody", "stype", "dilution_factor") %in% names(dil_ref))) {
    lkp <- unique(dil_ref[, c("antibody", "stype", "dilution_factor"), drop = FALSE])
    names(lkp) <- c("feature", "stype", ".dil_resolved")
    df <- merge(df, lkp, by = c("feature", "stype"), all.x = TRUE)
    df$dilution <- ifelse(!is.na(df$.dil_resolved), as.numeric(df$.dil_resolved),
                          suppressWarnings(as.numeric(gsub("\\|.*", "", as.character(df$dilution)))))
    df$.dil_resolved <- NULL
  } else {
    df$dilution <- suppressWarnings(as.numeric(gsub("\\|.*", "", as.character(df$dilution))))
  }
  df
}


# ---- Split into one commit unit per feature (isotype) -----------------------

.flow_feature_set <- function(frames) {
  feats <- character()
  for (nm in c("samples", "standards", "controls", "blanks")) {
    df <- frames[[nm]]
    if (!is.null(df) && "feature" %in% names(df))
      feats <- c(feats, as.character(df$feature))
  }
  sort(unique(feats[!is.na(feats) & nzchar(trimws(feats))]))
}

# The real antigen for a unit: flow has exactly one target antigen per
# experiment, listed (possibly repeated per feature) in antigen_list.
.flow_resolve_antigen <- function(al) {
  ag_vals <- if (!is.null(al) && "antigen_abbreviation" %in% names(al))
    unique(as.character(al$antigen_abbreviation)) else character()
  ag_vals <- ag_vals[!is.na(ag_vals) & nzchar(trimws(ag_vals)) &
                     tolower(trimws(ag_vals)) != tolower(AI_TEXT_WILDCARD)]
  if (length(ag_vals) == 1L) ag_vals else NA_character_
}

# Thread the antigen onto a specimen frame so curve_lookup records it (flow
# response has no per-well antigen). Only fills when absent/blank/none.
.flow_stamp_antigen <- function(df, antigen_val) {
  if (is.null(df) || !nrow(df) || is.na(antigen_val)) return(df)
  if (!"antigen" %in% names(df)) {
    df$antigen <- antigen_val
  } else {
    empty <- is.na(df$antigen) | !nzchar(trimws(as.character(df$antigen))) |
             tolower(trimws(as.character(df$antigen))) == tolower(AI_TEXT_WILDCARD)
    df$antigen[empty] <- antigen_val
  }
  df
}

# Combined unit: every feature (analyte) together under the single shared
# antigen, landed as its own experiment (base name + "comb", truncated to the
# 15-char accession limit) ALONGSIDE the per-feature units -- never replacing
# them.
.flow_combined_unit <- function(frames) {
  base_exp    <- attr(frames, "base_experiment")
  al          <- frames$antigen_list
  antigen_val <- .flow_resolve_antigen(al)

  suffix     <- "comb"
  base_trunc <- substr(base_exp %||% "", 1, max(0L, 15L - nchar(suffix)))
  exp_comb   <- paste0(base_trunc, suffix)

  list(
    experiment   = exp_comb,
    header       = frames$header,
    samples      = .flow_stamp_antigen(frames$samples,   antigen_val),
    standards    = .flow_stamp_antigen(frames$standards, antigen_val),
    blanks       = .flow_stamp_antigen(frames$blanks,    antigen_val),
    controls     = .flow_stamp_antigen(frames$controls,  antigen_val),
    antigen_list = al
  )
}

.flow_split_experiments <- function(frames) {
  feats    <- .flow_feature_set(frames)
  base_exp <- attr(frames, "base_experiment")
  al_all   <- frames$antigen_list
  if (!length(feats)) return(default_split_experiments(frames))

  slice_feat <- function(df, feat) {
    if (is.null(df) || !nrow(df) || !"feature" %in% names(df)) return(df)
    out <- df[df$feature == feat, , drop = FALSE]
    rownames(out) <- NULL
    out
  }

  per_feature <- lapply(feats, function(feat) {
    exp_feat <- .flow_unit_experiment(base_exp, feat)

    # antigen_list for this isotype: slice if it already carries feature,
    # otherwise tag it with this feature.
    al <- al_all
    if (!is.null(al) && nrow(al)) {
      if ("feature" %in% names(al)) {
        al <- al[al$feature == feat, , drop = FALSE]
      } else {
        al$feature <- feat
      }
      rownames(al) <- NULL
    }

    antigen_val <- .flow_resolve_antigen(al)

    list(
      experiment   = exp_feat,
      header       = frames$header,          # all plates; backend stamps experiment
      samples      = .flow_stamp_antigen(slice_feat(frames$samples,   feat), antigen_val),
      standards    = .flow_stamp_antigen(slice_feat(frames$standards, feat), antigen_val),
      blanks       = .flow_stamp_antigen(slice_feat(frames$blanks,    feat), antigen_val),
      controls     = .flow_stamp_antigen(slice_feat(frames$controls,  feat), antigen_val),
      antigen_list = al
    )
  })

  # Land every analyte together under the shared antigen too, unless the
  # uploader opted out. Nothing to combine when there's only one feature.
  if (length(feats) > 1L && isTRUE(attr(frames, "combine_experiment")))
    per_feature <- c(per_feature, list(.flow_combined_unit(frames)))

  per_feature
}


# ---- Registration -----------------------------------------------------------

local({
  flow <- new_assay_reader(
    assay = "flow", format_id = "flowjo", label = "Post-gating Flow (FlowJo .xlsx)",
    accept = c(".xlsx", ".xls"),
    parse_raw         = .flow_parse_raw,
    make_template     = .flow_make_template,
    parse_layout      = .flow_parse_layout,
    validate_sheets   = .flow_validate_sheets,
    assemble          = .flow_assemble,
    split_experiments = .flow_split_experiments
  )
  register_assay_format(flow)
})
