CREATE CONSTRAINT user_id_unique IF NOT EXISTS FOR (u:User) REQUIRE u.user_id IS UNIQUE;
CREATE INDEX user_username IF NOT EXISTS FOR (u:User) ON (u.username);
