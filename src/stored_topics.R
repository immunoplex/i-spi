# =============================================================================
# stored_topics.R  --  the Help notes of the pattern cards (patterns.<id>, patterns.index) and of the literature
# notes the cards cite (data.results.lit.<slug>), read from the
# stored card library (calib_diag_topic) when a note is OPENED. The app keeps no copy of them: help_entry_for_id()
# asks the reader set in app.R (options(ispi.help_topic_reader)) for an id that begins "patterns." or "data.results.lit." and the file
# registry does not hold. Nothing works without the database, so there is no file fallback.
# The rule version is the latest published one; a note is cached per (rule version, id), because a published
# library never changes. The note's "see also" links and references come from the stored card (its references).
# =============================================================================

.st_cache <- new.env(parent = emptyenv())
ST_RULE_TTL <- 600      # seconds the latest rule version is trusted

# The latest published rule version, or NA when it cannot be read.
st_latest_rule_version <- function(pool, read = NULL, now = Sys.time()) {
  hit <- .st_cache$rule
  if (!is.null(hit) && as.numeric(difftime(now, hit$at, units = "secs")) < ST_RULE_TTL) return(hit$rv)
  r <- tryCatch(if (!is.null(read)) read(pool) else
    .calib_q(pool, sprintf("SELECT rule_version FROM %s ORDER BY published_at DESC LIMIT 1", .tbl("calib_diag_rules")))$rule_version,
    error = function(e) NULL)
  rv <- if (length(r)) as.character(r[1]) else NA_character_
  if (!is.na(rv)) .st_cache$rule <- list(rv = rv, at = now)
  rv
}

st_fetch_topic <- function(pool, rule_version, topic_id)
  .calib_q(pool, sprintf("SELECT topic_id, title, category, body_md FROM %s WHERE rule_version = $1 AND topic_id = $2", .tbl("calib_diag_topic")),
           params = list(rule_version, topic_id))

# A help-registry entry (the shape load_help() makes) from a stored topic row and, for patterns.<id>, its card.
st_entry <- function(row, card = NULL) {
  refs <- lapply(.fd_or(card$references, list()), function(r) if (is.list(r)) r else list(text = as.character(r)))
  see <- unique(Filter(function(x) !is.null(x) && nzchar(x),
                       vapply(.fd_or(card$references, list()), function(r) if (is.list(r)) as.character(.fd_or(r$help_id, "")) else "", character(1))))
  list(id = row$topic_id[1], title = row$title[1], category = tolower(as.character(row$category[1])), audience = "user",
       body = trimws(as.character(row$body_md[1])), more = NULL, params = character(0), see_also = see,
       schema_table = NA_character_, topic = NA_character_, references = refs)
}

# The entry of one help id, or NULL (not a stored topic, or the database could not be read).
st_topic_entry <- function(pool, help_id, read_rule = NULL, read_topic = st_fetch_topic, read_cards = sc_cards) {
  if (!is.character(help_id) || length(help_id) != 1L || !grepl("^(patterns|data\\.results\\.lit)\\.", help_id)) return(NULL)
  rv <- st_latest_rule_version(pool, read_rule)
  if (is.na(rv)) return(NULL)
  key <- paste(rv, help_id)
  if (!is.null(.st_cache[[key]])) return(.st_cache[[key]])
  row <- tryCatch(read_topic(pool, rv, help_id), error = function(e) NULL)
  if (is.null(row) || !nrow(row)) return(NULL)
  id <- sub("^patterns\\.", "", help_id)
  card <- if (id %in% PATTERN_IDS) tryCatch(read_cards(pool, rv)[[id]], error = function(e) NULL) else NULL
  e <- st_entry(row, card)
  .st_cache[[key]] <- e
  e
}
