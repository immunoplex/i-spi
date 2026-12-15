# =============================================================================
# stored_cards.R  --  the pattern cards and the finding map, read from the stored card library
# (calib_diag_card.card_json and calib_diag_rules.finding_map_json of the run's rule version).
# A published library never changes under one rule version, so a read is kept for the session.
# The app holds no copy of the card text.
# =============================================================================

.sc_lib <- new.env(parent = emptyenv())

# Named list (by PATTERN_IDS order) of the parsed card_json of a card frame (card_id, card_json).
# A card whose JSON does not parse, or whose id does not match its row, is left out.
sc_cards_parse <- function(card) {
  if (is.null(card) || !nrow(card) || !"card_json" %in% names(card)) return(NULL)
  out <- lapply(seq_len(nrow(card)), function(i) {
    x <- tryCatch(jsonlite::fromJSON(as.character(card$card_json[i]), simplifyVector = FALSE), error = function(e) NULL)
    if (is.null(x) || !identical(as.character(x$id), as.character(card$card_id[i]))) NULL else x
  })
  names(out) <- as.character(card$card_id)
  out <- out[!vapply(out, is.null, logical(1))]
  out <- out[order(match(names(out), PATTERN_IDS))]
  if (length(out)) out else NULL
}

# The finding map (finding, cards, reason, short_message) from calib_diag_rules.finding_map_json.
sc_map_parse <- function(json) {
  if (is.null(json) || length(json) != 1L || is.na(json) || !nzchar(json)) return(NULL)
  x <- tryCatch(jsonlite::fromJSON(json, simplifyVector = FALSE), error = function(e) NULL)
  if (!length(x)) return(NULL)
  data.frame(finding = vapply(x, function(f) as.character(f$finding), character(1)),
             cards = I(lapply(x, function(f) as.character(unlist(f$cards)))),
             reason = vapply(x, function(f) as.character(.fd_or(f$reason, "")), character(1)),
             short_message = vapply(x, function(f) as.character(.fd_or(f$short_message, "")), character(1)),
             stringsAsFactors = FALSE)
}

sd_fetch_finding_map <- function(pool, rule_version) {
  r <- .calib_q(pool, sprintf("SELECT finding_map_json::text AS j FROM %s WHERE rule_version = $1", .tbl("calib_diag_rules")),
                params = list(rule_version))
  if (nrow(r)) r$j[1] else NA_character_
}

# list(cards, map) of one rule version; NULL parts when the library cannot be read (nothing is kept then).
sc_library <- function(pool, rule_version, read_cards = sd_fetch_cards, read_map = sd_fetch_finding_map) {
  if (is.null(rule_version) || is.na(rule_version) || !nzchar(rule_version)) return(list(cards = NULL, map = NULL))
  hit <- .sc_lib[[rule_version]]
  if (!is.null(hit)) return(hit)
  cards <- tryCatch(sc_cards_parse(read_cards(pool, rule_version)$card), error = function(e) NULL)
  map <- tryCatch(sc_map_parse(read_map(pool, rule_version)), error = function(e) NULL)
  lib <- list(cards = cards, map = map)
  if (!is.null(cards) && !is.null(map)) .sc_lib[[rule_version]] <- lib
  lib
}

sc_cards <- function(pool, rule_version) sc_library(pool, rule_version)$cards
