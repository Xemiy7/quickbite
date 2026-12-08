-- Local development only: a separate database for the automated API test suite,
-- so running tests never touches the seeded development data.
-- Prisma Migrate also needs CREATE/DROP on a shadow database during `migrate dev`.
CREATE DATABASE IF NOT EXISTS quickbite_test;
GRANT ALL PRIVILEGES ON quickbite_test.* TO 'quickbite'@'%';
GRANT CREATE, ALTER, DROP, REFERENCES, INDEX ON *.* TO 'quickbite'@'%';
GRANT ALL PRIVILEGES ON `prisma_migrate_shadow_db%`.* TO 'quickbite'@'%';
FLUSH PRIVILEGES;
