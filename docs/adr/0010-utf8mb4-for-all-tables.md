# Store text as utf8mb4 with the utf8mb4_0900_ai_ci collation

Every table and the database default use `utf8mb4` and `utf8mb4_0900_ai_ci`, which is MySQL 8.4's default. Production
had a mix of `utf8mb3`, which can't store 4-byte characters such as emoji, and `latin1`, which can't store "ā" either.
The newer tables were `latin1` because the database default was.

`api_statistics` is the one exception. Converting a table rebuilds it and blocks writes, every API call writes to this
one, and it is nearly all of the database. Convert it once its old rows have been trimmed (#1874).

This collation counts trailing spaces when matching, where the old ones ignored them, so policy names are stripped on
save, and trailing spaces are ignored on API keys. `api_statistics` still can't record characters outside `latin1` or
`utf8mb3` until it is converted.

Converting widens `text` columns by one size (to `mediumtext` or `longtext`) on databases that held `latin1` or
`utf8mb3`, such as production. A database loaded from `db/schema.rb` keeps the narrower types. We accept the difference
rather than rebuild again.
