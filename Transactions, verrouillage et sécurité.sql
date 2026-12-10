--Rappel des fondamentaux : Les Transactions


-- Début de la transaction
BEGIN TRANSACTION;

-- Opérations
UPDATE comptes SET solde = solde - 100 WHERE id_compte = 1;
UPDATE comptes SET solde = solde + 100 WHERE id_compte = 2;

-- Confirmation
COMMIT;

-- En cas d'erreur, on annule
-- ROLLBACK;

--Les propriétés ACID en détail

-- Exemple d'atomicité
BEGIN;
INSERT INTO commandes (id_client, montant) VALUES (1, 500);
-- Si cette ligne échoue, l'insertion ci-dessus sera annulée
UPDATE stock SET quantite = quantite - 1 WHERE id_produit = 10;
COMMIT;

--Gestion des erreurs et ROLLBACK

BEGIN;

-- Vérification préalable
SELECT COUNT(*) INTO v_count FROM clients WHERE id = 1;

IF v_count = 0 THEN
    -- Le client n'existe pas, on annule
    ROLLBACK;
    RAISE EXCEPTION 'Client introuvable';
END IF;

-- Opérations principales
INSERT INTO commandes (id_client, date_commande) VALUES (1, NOW());
UPDATE clients SET dernier_achat = NOW() WHERE id = 1;

COMMIT;

--Niveaux d'isolation : Le problème de la concurrence

-- Configuration du niveau d'isolation (PostgreSQL)
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;

-- Exemple de non-repeatable read (si niveau insuffisant)
BEGIN;
SELECT solde FROM comptes WHERE id = 1; -- Résultat : 100
-- (Une autre transaction modifie le solde à 150 et commit)
SELECT solde FROM comptes WHERE id = 1; -- Résultat : 150 (anomalie !)
COMMIT;

--Analyse des anomalies : Dirty Read et Non-repeatable Read

-- Transaction A (niveau Read Uncommitted)
BEGIN;
SELECT solde FROM comptes WHERE id = 1; -- Lit 100

-- Transaction B (en parallèle)
BEGIN;
UPDATE comptes SET solde = 200 WHERE id = 1;
-- Pas encore de COMMIT

-- Retour Transaction A
SELECT solde FROM comptes WHERE id = 1; -- Lit 200 (dirty read !)

-- Transaction B
ROLLBACK; -- Les 200 n'existent plus, mais A les a lus

--Phantom Reads et Serializable

-- Transaction A (niveau Repeatable Read)
BEGIN;
SELECT * FROM commandes WHERE date_commande > '2023-01-01';
-- Retourne 5 lignes

-- Transaction B (en parallèle)
BEGIN;
INSERT INTO commandes (date_commande) VALUES ('2023-02-01');
COMMIT;

-- Retour Transaction A
SELECT * FROM commandes WHERE date_commande > '2023-01-01';
-- Retourne 6 lignes (phantom read !)

--Mécanismes de verrouillage (Locks)

-- Verrou explicite (PostgreSQL)
BEGIN;

-- Verrou partagé pour lecture
SELECT * FROM comptes WHERE id = 1 FOR SHARE;

-- Verrou exclusif pour écriture
SELECT * FROM comptes WHERE id = 1 FOR UPDATE;

-- Modifie la ligne verrouillée
UPDATE comptes SET solde = solde - 50 WHERE id = 1;

COMMIT; -- Libère le verrou

--Deadlocks : Détection et prévention

-- Transaction A
BEGIN;
UPDATE comptes SET solde = solde - 10 WHERE id = 1; -- Verrouille la ligne 1
-- Attend le verrou sur la ligne 2...

-- Transaction B
BEGIN;
UPDATE comptes SET solde = solde + 10 WHERE id = 2; -- Verrouille la ligne 2
-- Attend le verrou sur la ligne 1...

-- DEADLOCK ! A attend B, B attend A

-- Stratégie : accès ordonné
BEGIN;
-- Toujours traiter les comptes par id croissant
UPDATE comptes SET solde = solde - 10 WHERE id = 1;
UPDATE comptes SET solde = solde + 10 WHERE id = 2;
COMMIT;

--Optimisation des transactions


-- Mauvais : transaction longue avec logique métier
BEGIN;
SELECT * FROM produits WHERE id = 1;
-- Calculs complexes en mémoire (hors SQL)
UPDATE produits SET prix = nouveau_prix WHERE id = 1;
COMMIT;

-- Bon : logique métier hors transaction
SELECT * FROM produits WHERE id = 1;
-- Calculs complexes en mémoire
BEGIN;
UPDATE produits SET prix = nouveau_prix WHERE id = 1;
COMMIT;


BEGIN;
SAVEPOINT sp1;
-- Opérations risquées
-- Si erreur : ROLLBACK TO sp1;
COMMIT;

--Création d'utilisateurs et rôles

-- Création d'un utilisateur pour l'application web
CREATE USER app_user WITH PASSWORD 'mot_de_passe_fort';

-- Création d'un utilisateur pour les rapports (lecture seule)
CREATE USER report_user WITH PASSWORD 'mot_de_passe_fort2';

-- Création d'un rôle (groupe d'utilisateurs)
CREATE ROLE role_lecteur;
CREATE ROLE role_ecrivain;

-- Attribution des rôles
GRANT role_lecteur TO report_user;
GRANT role_ecrivain TO app_user;



--Attribution des privilèges (GRANT/REVOKE)

-- Donner les droits de lecture sur la table clients
GRANT SELECT ON clients TO app_user;

-- Donner les droits de lecture et écriture sur la table commandes
GRANT SELECT, INSERT, UPDATE ON commandes TO app_user;

-- Donner le droit de supprimer (à éviter pour un utilisateur applicatif)
-- GRANT DELETE ON commandes TO app_user;

-- Retirer un privilège
REVOKE INSERT ON commandes FROM app_user;

-- Donner tous les privilèges (à éviter en production)
-- GRANT ALL PRIVILEGES ON * TO app_user;

-- Donner le droit d'utiliser le schéma public
GRANT USAGE ON SCHEMA public TO app_user;

-- Donner le droit de créer des objets dans un schéma
GRANT CREATE ON SCHEMA app_schema TO app_user;

--Audit et bonnes pratiques de sécurité

-- PostgreSQL : voir les privilèges sur une table
SELECT grantee, privilege_type
FROM information_schema.table_privileges
WHERE table_name = 'comptes';

-- Voir les rôles d'un utilisateur
SELECT rolname
FROM pg_roles
WHERE rolname IN (SELECT rolname FROM pg_auth_members WHERE member = 'app_user'::regrole);

-- MySQL : voir les privilèges
SHOW GRANTS FOR 'app_user'@'%';

-- Utilisateur applicatif : droits limités
CREATE USER app_prod WITH PASSWORD '...';
GRANT CONNECT ON DATABASE prod_db TO app_prod;
GRANT USAGE ON SCHEMA public TO app_prod;
GRANT SELECT, INSERT, UPDATE ON clients, commandes TO app_prod;
GRANT USAGE ON SEQUENCE commandes_id_seq TO app_prod;

-- Utilisateur de backup : droits étendus
CREATE USER backup_user WITH PASSWORD '...';
GRANT CONNECT ON DATABASE prod_db TO backup_user;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO backup_user;