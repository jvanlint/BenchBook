# Shipped stores

Libraries made by the code of each release that shipped a new schema, so
`ShippedStoreUpgradeTests` can check today's app still opens and upgrades
them. All the data is made up. Each store is one SQLite file (its write-ahead
log folded in); the tests open a copy, never these files.

| Store | Made by | Schema |
|---|---|---|
| `Schema1.store` | BenchBook 1.0.0 | 1 |
| `Schema6.store` | BenchBook 1.3.0 (1.1.0 to 1.3.0 shipped schema 6) | 6 |
| `Schema7.store` | BenchBook 1.5.0 (1.4.0 and 1.5.0 shipped schema 7) | 7 |
| `Schema8.store` | BenchBook 1.7.5 (1.6.0 to 1.7.5 shipped schema 8), from `Schema7.store` plus an entry sheet | 8 |
| `Schema9.store` | BenchBook 1.8.0, from `Schema8.store` with project 1 a favourite | 9 |
| `Schema10.store` | BenchBook 1.9.0, from `Schema9.store` with an oval (markup 110, kind `ellipse`) on build photo 90 | 10 |

Schemas 2 to 5 were steps inside 1.1.0 and never reached users on their own.
From schema 8 on, each store is the previous one opened and upgraded by the
release's own code, with the schema's new tables and fields filled in, so
every store holds the same records and the same checks apply to each.

## Adding a store when a release ships a new schema

Never change a store once it's committed.

1. Check the release out into a worktree:
   `git worktree add --detach <folder> v<version>`.
2. Add a test file to the worktree's package tests
   (`Packages/BenchBookKit/Tests/BenchBookKitTests`) that opens
   `PersistenceController.makeContainer(configuration:)` with
   `ModelConfiguration(schema: PersistenceController.schema, url:)`, inserts
   records with fixed ids (`00000000-0000-4000-8000-<12 digits>`) and every
   new table and field filled in, and saves.
3. Run that test with the `BenchBookKit-Package` scheme. Releases before
   the package (1.5.0 and earlier) had their tests in `BenchBookTests`,
   which run inside the sandboxed app, so build those without signing to
   write outside its container: `CODE_SIGNING_ALLOWED=NO`.
4. Fold the log into the store:
   `sqlite3 SchemaN.store "PRAGMA wal_checkpoint(TRUNCATE); PRAGMA journal_mode=DELETE;"`.
5. Copy `SchemaN.store` here, and add a test to `ShippedStoreUpgradeTests`
   that checks its records after the upgrade. Add the schema to
   `shippedSchemaMatchesItsStore` and its hash to `shippedHashes`.

The stores are made with the macOS on which they were generated, not the one
each release first ran on. They check the shipped schema code and the
upgrade stages, not differences between macOS versions' SwiftData.
