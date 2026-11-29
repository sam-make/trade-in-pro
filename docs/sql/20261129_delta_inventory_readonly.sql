-- Trade-In Pro: inventaire agrégé source/cible, lecture seule.
-- Exécuter séparément sur chaque base par un canal privé.
-- Ne compare ni les contenus ni les suppressions ; aucun export de données.
BEGIN TRANSACTION READ ONLY;
SELECT t.table_name,
       string_agg(DISTINCT k.column_name, ', ' ORDER BY k.column_name)
         FILTER (WHERE tc.constraint_type = 'PRIMARY KEY') AS primary_key_columns,
       bool_or(c.column_name = 'created_at') AS has_created_at,
       bool_or(c.column_name = 'updated_at') AS has_updated_at
FROM information_schema.tables t
JOIN information_schema.columns c USING (table_catalog, table_schema, table_name)
LEFT JOIN information_schema.table_constraints tc
  ON tc.table_schema=t.table_schema AND tc.table_name=t.table_name
  AND tc.constraint_type='PRIMARY KEY'
LEFT JOIN information_schema.key_column_usage k
  ON k.constraint_schema=tc.constraint_schema AND k.constraint_name=tc.constraint_name
  AND k.table_name=tc.table_name
WHERE t.table_schema='public' AND t.table_type='BASE TABLE'
GROUP BY t.table_name ORDER BY t.table_name;
COMMIT;
