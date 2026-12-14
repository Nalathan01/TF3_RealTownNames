# Real Town Names (nalathan_staedtenamen)

Transport Fever 3 script mod. When the headquarters town of your map has a real name, a notice offers to rename the other towns after the same region. Stations, industries, depots, the headquarters and lines follow along. Names you set yourself are never overwritten.

## How it works

1. The country is detected from the name of the headquarters town. If that name is unknown, the country in which most other towns of the map exist is used.
2. The map is laid over the surroundings of the headquarters town like a miniature, about 120 km across (less in small countries), anchored at the headquarters town.
3. Each other town gets the most populous unused place close to its position. The search radius grows from 12 km until a free place is found, so the names stay in the region. Districts of large cities are not used.

50 European countries, places with at least 1,000 inhabitants. No other mod is required.

## Data and license

Place names, coordinates and population figures come from GeoNames (https://www.geonames.org), licensed under Creative Commons Attribution 4.0 (https://creativecommons.org/licenses/by/4.0/). The files in `content/staedtenamen/orte/` are an extract of that data (names in the main language of each country, built from the GeoNames dump `cities1000` and the per-country alternate names).

The code of this mod is not part of the GeoNames data.

## Coming later

The mod will be extended to the whole world.

## Feedback and contributions

Bug reports, ideas and contributions are welcome through GitHub Issues.
