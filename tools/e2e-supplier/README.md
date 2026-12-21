# e2e supplier (harness only, never shipped)

A content-only stand-in for the Modern Industrialization metal ingots, loaded by
`tools/e2e.sh` with `--dev-mod` so the Iron Jetpacks mod-metal recipes have the
supplied-ingot tag members a real pack gets from Modern Industrialization.

Why it exists: the hosted harness installs exactly one native package
(`native-build "$PWD"` on the port root), so the real Modern Industrialization
port cannot be co-installed, and the `#c:ingots/<metal>` tags this port ships
are empty. This fixture registers the same item ids and tag memberships the MI
port ships at the same pin (`modern_industrialization:<metal>_ingot`, template
`minecraft:paper`, member of `c:ingots/<metal>`) for the six mod metals the
port's recipes use: bronze, silver, steel, electrum, invar and platinum.

What it does not prove: that Modern Industrialization itself loads next to the
port. That co-install remains unrouted. The craft proof is about the Iron
Jetpacks recipe side: tag resolution, tier stamping and ingredient consumption.
