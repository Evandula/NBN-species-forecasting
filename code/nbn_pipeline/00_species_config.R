# =============================================================================
# 00  Species configuration
#
# For each species: the target group used to describe the observation system,
# the scored region, and the four environmental variables used in the ENFA.
# Sourced by 00_settings.R, which sets SPECIES first. Defines GROUP, REGION
# and ENFA_VARS.
#
# Target groups are NBN Atlas filter queries for taxa recorded by the same
# observers, methods or expertise as the focal species. The focal species
# itself is removed in 01.
#
# ENFA variables are four per species, chosen from the literature; four
# because the available layers are strongly correlated.
# =============================================================================

or_filter <- function(field, values)
  paste0("(", paste0(field, ':"', values, '"', collapse = " OR "), ")")

MACRO_MOTHS <- or_filter("family", c("Erebidae", "Noctuidae", "Geometridae",
  "Notodontidae", "Sphingidae", "Lasiocampidae", "Drepanidae", "Nolidae"))
SEABIRDS    <- or_filter("family", c("Alcidae", "Laridae", "Sulidae",
  "Procellariidae", "Hydrobatidae", "Phalacrocoracidae", "Stercorariidae"))
RAPTORS     <- or_filter("family", c("Accipitridae", "Pandionidae", "Falconidae"))

SPECIES_CONFIG <- list(

  # southern moth limited by warmth and frost, recorded mostly in gardens
  Euplagia_quadripunctaria = list(
    group  = MACRO_MOTHS,
    region = "South East",
    enfa   = c("tasmax", "groundfrost", "rainfall", "urban")),

  # burrows on low, steep coastal ground (steep and low = cliff)
  Fratercula_arctica = list(
    group  = SEABIRDS,
    region = "South East",
    enfa   = c("coastal", "steep_share", "mean_elevation", "tasmax")),

  # coasts, estuaries and large waters, with large trees for nesting
  Haliaeetus_albicilla = list(
    group  = RAPTORS,
    region = "South East",
    enfa   = c("dist_coast_km", "water", "woodland", "mean_elevation")),

  # rivers, scarce where built up
  Lutra_lutra = list(
    group  = '(family:"Mustelidae" OR genus:"Arvicola")',
    region = "South East",
    enfa   = c("river_km", "pond_share", "urban", "rainfall")),

  # fishes standing waters, nests in conifers
  Pandion_haliaetus = list(
    group  = RAPTORS,
    region = "Scotland",
    enfa   = c("pond_share", "conifer", "river_km", "mean_elevation")),

  # roosts in buildings, forages over water and woodland edge
  Pipistrellus_pipistrellus = list(
    group  = '(order:"Chiroptera")',
    region = "South East",
    enfa   = c("urban", "woodland", "pond_share", "tasmin")),

  # conifer rather than woodland in general; target group of conspicuous
  # land mammals
  Sciurus_vulgaris = list(
    group  = '(order:"Lagomorpha" OR family:"Cervidae" OR family:"Erinaceidae" OR family:"Talpidae" OR family:"Canidae" OR family:"Mustelidae")',
    region = "South East",
    enfa   = c("conifer", "broadleaf", "urban", "mean_elevation")),

  # breeds in ponds, on land nearby the rest of the year; clay holds water
  Triturus_cristatus = list(
    group  = '(class:"Amphibia")',
    region = "South East",
    enfa   = c("pond_share", "woodland", "clay_0.5cm_mean_1000", "groundfrost")),

  # heath and woodland edge on acid organic soils
  Vipera_berus = list(
    group  = '(class:"Reptilia")',
    region = "South East",
    enfa   = c("heath", "woodland", "soc_0.5cm_mean_1000", "mean_elevation"))
)

if (!exists("SPECIES")) stop("set SPECIES in 00_settings.R")
if (is.null(SPECIES_CONFIG[[SPECIES]])) stop("no configuration for ", SPECIES)

GROUP     <- SPECIES_CONFIG[[SPECIES]]$group
REGION    <- SPECIES_CONFIG[[SPECIES]]$region
ENFA_VARS <- SPECIES_CONFIG[[SPECIES]]$enfa
