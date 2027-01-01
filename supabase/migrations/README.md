# Supabase Migrations

`0001_initial_schema.sql` is the read-only baseline snapshot of the `public` schema, RLS policies, functions, and triggers (including custom triggers on `auth.users`).

## Adding Future Changes

1. Do not edit `0001_initial_schema.sql` after it is merged.
2. Add a new numbered file for every schema change, for example `0002_restrict_profiles_select.sql`.
3. Include only DDL (tables, constraints, indexes, RLS policies, functions, and triggers). Never commit user data, emails, tokens, project IDs, or connection strings.
4. Keep changes reviewed in a pull request and test against a fresh local or staging database before applying changes in the Supabase Dashboard.
5. Storage buckets and storage policies are managed separately from `public` tables; record them explicitly if they change.
