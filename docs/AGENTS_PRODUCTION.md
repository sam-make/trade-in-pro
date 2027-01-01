# Équipe d'agents de préparation à la production

## Portée et réalité d'exécution

Les six fichiers `.codex/agents/*.toml` sont des **vrais rôles de sous-agents Codex**, chargés lorsque le dépôt est ouvert dans Codex. Ils ne sont ni des services cloud permanents, ni des agents en activité tant qu'aucune session Codex n'est lancée.
Les contrôles sans IA sont réalisés par GitHub Actions; ne pas confondre contrôle automatique et résultat d'audit métier.
Le coordinateur principal est le Codex qui reçoit la tâche; il consolide les avis et n'autorise jamais lui-même un déploiement non vérifié.

## Orchestration recommandée

1. Faire travailler en parallèle **security_auditor**, **data_migration**, **auth_specialist**, **qa_engineer**, **repairer_ux** et **release_engineer** sur l'état actuel de la PR 1, **en lecture seule** initialement.
2. Attendre les six rapports; chaque agent rend PASSÉ / ÉCHEC / NON VÉRIFIÉ avec chemins et preuves, gravité P0/P1/P2 et actions restantes.
3. Prioriser P0, puis P1. Le coordinateur assigne les correctifs non concurrents, intègre les changements sur `migration-cloudflare`, teste et met à jour NOTES.md et la documentation.
4. Réexécuter les tests GitHub et les audits avant de retirer un blocage. Une seule personne/agent fusionne les correctifs; les autres contrôlent.
5. Maintenir la PR en brouillon et la production Lovable en état de fonctionnement tant que le tableau GO/NO-GO n'est pas entièrement validé.

## Faits techniques établis le 20 novembre 2026

- GitHub : `sam-make/trade-in-pro`, branche `migration-cloudflare`, PR n°1.
- Base en service : Supabase dans Lovable Cloud; base autonome : `xuvaihwygkcwriqfnkbg`.
- Snapshot déjà copié sur la cible : 24/24 tables métier concordantes, 17 comptes et identités, UUID et hachages conformes.
- Les simulations SQL RLS ont fonctionné, mais **aucune connexion réelle avec mot de passe existant n'est validée**.
- Le dump utilisateur est privé et ne doit jamais être stocké dans le dépôt.
- La source Lovable peut encore évoluer; pas de synchronisation continue.
- Les avertissements du Security Advisor et l'email de réinitialisation doivent encore être vérifiés.

## Critères de GO (tous indispensables)

| Critère | Responsable | État initial |
| --- | --- | --- |
| Identité, mots de passe, redirections et e-mails testés en conditions réelles | auth_specialist | NON VÉRIFIÉ |
| 24 tables et Auth sans dérive juste avant bascule, gel des écritures | data_migration | NON VÉRIFIÉ (instantané seulement) |
| Accès multi-boutiques, RLS, privilèges et secrets | security_auditor | PARTIEL (RLS simulée, alertes) |
| Devis, clients, réparations, factures, scénarios d'erreur | qa_engineer | NON VÉRIFIÉ de bout en bout |
| Parcours mobile/ergonomie boutique | repairer_ux | NON VÉRIFIÉ en navigateur réel |
| Worker, bindings, CI, observabilité et retour arrière | release_engineer | PARTIEL (workflow manuel existant) |
| Approbation explicite de la bascule publique | coordinateur + propriétaire | NON ACQUISE |

## Ordre de livraison

- **P0** : vérifier authentification réelle et récupérations e-mail sur le nouveau projet.
- **P0** : contrôler Security Advisor et usage des fonctions `SECURITY DEFINER` sans casser les RLS.
- **P0** : tests fonctionnels critiques et parcours mobile.
- **P0** : procédure de synchronisation finale des modifications réalisées sur Lovable.
- **P1** : configurer la préproduction Cloudflare isolée, puis les secrets de production côté serveur par un canal protégé.
- **Dernier** : GO/NO-GO, déploiement après accord explicite et plan de retour arrière.

## Exemple d'instruction au coordinateur dans Codex

> Travaille sur `migration-cloudflare`. Lance en parallèle les six sous-agents définis dans `.codex/agents/` et attends leurs rapports. Consolide les constats P0/P1, corrige uniquement les points pouvant être testés sans toucher au site Lovable ni aux comptes des boutiques. Exécute les tests, actualise NOTES.md et conserve la PR 1 en brouillon. Aucun déploiement public ni changement irréversible sans nouveau feu vert.

Ne pas utiliser `--yolo` et ne pas croire qu'une instruction écrite dans le TOML crée à elle seule une restriction d'autorisation : les permissions réelles viennent de la session parent et des contrôles de CI.

## Revue ciblée des privilèges Supabase — 20 novembre 2026, séance 16 h 30

Contrôles **en lecture seule** sur la destination autonome `xuvaihwygkcwriqfnkbg` ; aucune migration SQL appliquée. L'alerte du Security Advisor est **confirmée** : 1 INFO (`rls_enabled_no_policy`) et 3 WARN (`anon_security_definer_function_executable`, `authenticated_security_definer_function_executable`, `auth_leaked_password_protection`). [Linter Supabase : fonctions accessibles aux anonymes](https://supabase.com/docs/guides/database/database-linter?lint=0028_anon_security_definer_function_executable).

Inventaire via `pg_proc`, `pg_namespace` et `has_function_privilege` : **12 fonctions `public` SECURITY DEFINER**, dont 10 exécutables par `anon` et `authenticated` ; `seed_default_rules(uuid)` et `seed_default_services(uuid)` sont déjà interdites à ces deux rôles. Les 10 autres comprennent `business_access_allowed`, `capture_shop_activity`, `current_shop_id`, `guard_member_access`, `has_role`, `is_super_admin`, `next_shop_reference`, `owner_analytics`, `record_shop_presence`, `super_admin_mutate`.

Analyse de code SQL vérifiée : `owner_analytics` et `super_admin_mutate` appellent `is_super_admin()` avant de lire/modifier des données. `next_shop_reference` dérive la boutique de `current_shop_id()` et refuse une boutique absente ; `record_shop_presence` exige un utilisateur, une boutique et un rôle. **Cela ne prouve pas** l'absence de contournement RLS : il faut des tests d'exécution avec JWT contrôlés et l'analyse des appels de chaque fonction.

**Risque P1 à examiner :** `has_role(_user_id uuid, _role app_role)` vérifie le rôle de l'identifiant fourni, sans comparer explicitement `_user_id` à `auth.uid()`. La fonction renvoie un booléen et ne livre pas directement les lignes métier, mais son exposition `anon` mérite un test d'énumération et une revue de ses dépendances RLS avant tout REVOKE. Ne pas modifier sa sémantique à l'aveugle.

**Actions sûres proposées :** inventorier les références de chaque fonction dans les politiques RLS, les triggers et le frontend ; identifier les RPC publiques nécessaires ; tester `anon`, deux boutiques et le super-admin avec des identités de test ; ensuite préparer une migration datée limitant uniquement les `EXECUTE` inutiles, revue par sécurité et QA. Ne pas appliquer de REVOKE à la base actuelle sans validation.

**État GO/NO-GO : sécurité = PARTIEL / NO-GO.** Le succès des tests CI prouve la compilation et les contrôles statiques, pas la sécurité d'une connexion réelle. Le test Auth historique, le navigateur mobile, le delta Lovable final et la validation explicite restent obligatoires.

## Actualisation GO/NO-GO — 21 novembre 2026
| Critère | État | Preuve / réserve |
| --- | --- | --- |
| CI qualité et contrôles statiques | PASSÉ au commit d8d28f0c ; nouveau correctif en attente | [CI 44822489125](https://github.com/sam-make/trade-in-pro/actions/runs/44822489125) |
| Smoke HTTP de l'aperçu après nouveau build | ÉCHEC / À REVALIDER | [Run 44822475869](https://github.com/sam-make/trade-in-pro/actions/runs/44822475869) ; déploiement Preview constaté après lancement du contrôle ; temporisation ajoutée dans le script |
| Comptes et tables sur Supabase cible | PARTIEL | SELECT lecture seule : 17 comptes, 17 identités, 24 tables ; aucun login réel testé |
| Sécurité RLS et fonctions privilégiées | NO-GO | Advisor : 3 INFO RLS sans politique, 10 WARN anon, 10 WARN authenticated, 1 WARN protection mot de passe ; revue nécessaire avant toute migration |
| Synchronisation Lovable, Auth historique, métier et mobile | NON VÉRIFIÉ | Aucune comparaison finale ou authentification réelle lors de cette exécution |
| Déploiement public Cloudflare | INTERDIT | Approbation explicite non obtenue ; PR #1 reste en brouillon |

La temporisation du smoke HTTP corrige une condition de concurrence possible ; elle **ne constitue pas une validation du rendu courant**. Aucun secret, compte, production Lovable ou base métier modifié.


## Contrôle GO/NO-GO du 23 novembre 2026, 16 h 29 (Europe/Amsterdam)
| Critère | Verdict | Preuve |
| --- | --- | --- |
| Qualité / compilation / scan secrets | PASSÉ pour `ff77c65` | [CI 45141286968](https://github.com/sam-make/trade-in-pro/actions/runs/45141286968), jobs réussis |
| Pages publiques et redirections hors session | PASSÉ pour le smoke HTTP/Chrome | [Run 45141278223](https://github.com/sam-make/trade-in-pro/actions/runs/45141278223), job réussi ; ne valide pas l'authentification réelle |
| Supabase cible | PARTIEL | Projet `ACTIVE_HEALTHY` ; SELECT 17 comptes, 17 identités, 24 tables, 24 RLS |
| Cloudflare et secrets | PARTIEL / NO-GO métier | Worker lié au bon projet, route publique désactivée, Preview activée ; clé serveur absente du Worker de base, présence dans Preview non confirmée lors de ce contrôle |
| Auth réelle, RLS JWT, métiers, delta Lovable, mobile authentifié, rollback | NON VÉRIFIÉ | Aucun test complet avec comptes contrôlés et aucune synchronisation finale lors de ce contrôle |
| Autorisation de bascule | NON ACQUISE | PR #1 non fusionnée ; déploiement public interdit |

**Décision : NO-GO.** Revoir les secrets de la Preview par canal protégé, tester les parcours authentifiés et contrôler le delta Lovable avant toute nouvelle décision. Ce contrôle a été effectué en lecture seule côté Cloudflare et Supabase.


## Audit P0 du 25 novembre 2026
- PR #1 ouverte en brouillon ; CI et contrôle agents réussis sur `9e329b4` (résultats GitHub Actions associés au commit).
- Supabase cible, SELECT sur pg_proc/pg_depend/pg_policy/pg_trigger : dépendances directes des politiques pour `current_shop_id` **49**, `business_access_allowed` **36**, `has_role` **18**, `is_super_admin` **2**. Ces nombres ne sont pas additifs. Une révocation globale pourrait casser les politiques.
- `capture_shop_activity` et `guard_member_access` retournent trigger et sont utilisées par **4** et **2** triggers respectivement ; EXECUTE anon encore accordé. Candidats à une restriction ciblée après test transactionnel des triggers et revue des privilèges hérités PUBLIC. Les quatre autres fonctions exposées sans dépendance directe de policy/trigger doivent être examinées pour appels RPC et dépendances indirectes.
- Worker Cloudflare de base : deux bindings publics présents, clé serveur absente ; Preview spécifique non inspectée aujourd'hui.
- GO/NO-GO : **NO-GO**. Auth historique, JWT réels, écritures métier, delta Lovable final et rollback NON VÉRIFIÉS. Aucun SQL appliqué ni changement Lovable/production.


## Contrôle sécurité du 26 novembre 2026
- SELECT pg_proc/aclexplode/pg_trigger sur Supabase cible : les deux fonctions trigger capture_shop_activity et guard_member_access n'accordent pas EXECUTE à PUBLIC, mais anon et authenticated disposent du privilège effectif ; 4 et 2 triggers existants.
- Brouillon non appliqué : [restriction ciblée](sql/20261126_trigger_execute_draft.sql). Revue et tests isolés des triggers, écritures métier, héritages et rollback obligatoires avant application.
- GO/NO-GO : sécurité PARTIEL/NO-GO ; Auth réelle, JWT multi-boutiques, métier, delta Lovable et rollback NON VÉRIFIÉS. Aucun changement SQL ou production.


## Contrôle du 27 novembre 2026
- PR #1 : brouillon ouvert, tête `400e234b693a8573a936e9b33f77c53120a952d6`, base `54b3a729d25e8766c5b855bf67482cc1ebd915ad`. API GitHub : `mergeable=false` ; cause exacte à diagnostiquer sans fusion ni rebase automatique. Aucun run déclenché par PR retourné pour cette tête (API limitée aux runs PR).
- Supabase cible : SELECT agrégé confirmé, 24 tables publiques et 24 RLS activées. Ne prouve pas l'isolation JWT.
- NO-GO : Auth réelle, JWT, métier, delta source/cible et rollback non vérifiés ; Cloudflare accessible par connecteur mais Worker/Preview non inspectés ce jour. Six sous-agents non exécutés ; cinq revues complètes non vérifiées. Aucun SQL appliqué, aucune production modifiée.


## Contrôle P0 du 28 novembre 2026
- Vérification statique : workspace.functions.ts sélectionne context.supabase (JWT/RLS) pour ensureWorkspace si la clé admin manque ; workspace.server.ts interdit alors le provisioning. client.server.ts initialise le client privilégié paresseusement via Proxy. Un compte déjà provisionné peut donc théoriquement charger son espace sans clé admin ; ce parcours reste NON TESTÉ en conditions réelles. createEstimation utilise toujours supabaseAdmin.
- PR #1 : mergeable=false, tête 6a364e0 ; aucun run PR retourné pour cette tête (API limitée). Auth réelle, JWT, métier, delta et rollback NON VÉRIFIÉS ; NO-GO. Aucun correctif applicatif justifié par cette inspection seule.


## 29 novembre 2026 — préparation delta
- Inventaire SQL agrégé en transaction READ ONLY : docs/sql/20261129_delta_inventory_readonly.sql. Identifie clés primaires et disponibilité created_at/updated_at, sans lignes métier. Non exécuté sur source/cible ; ne prouve ni concordance ni suppressions.
- PR #1 ouverte, mergeable=false ; Auth réelle, RLS JWT, métier, delta et rollback NON VÉRIFIÉS. NO-GO. Aucune modification SQL appliquée.


## 30 novembre 2026 — inventaire cible exécuté
- PASSÉ : script docs/sql/20261129_delta_inventory_readonly.sql exécuté en transaction READ ONLY sur Supabase cible. 24 tables, toutes avec PK ; 3 PK composites ; 9 tables avec updated_at, 15 sans. Les ensembles de colonnes PK et la présence de created_at/updated_at concordent avec l'inventaire source fourni du 26/11 ; ordre des colonnes composites non contrôlé par ce script (tri alphabétique).
- NON VÉRIFIÉ : contenu, suppressions, Auth/Storage, delta final, JWT, tests métier, rollback. Aucun accès à la source Lovable. PR #1 mergeable=false, tête inspectée 305c9aa ; aucun run PR retourné pour cette tête. Connecteur Cloudflare accessible, Preview non inspectée. NO-GO.
- Aucun SQL d'écriture ni changement production. Les cinq revues complètes et sous-agents restent non exécutés.


## Contrôle autonome du 19 décembre 2026 — lecture seule

- Branche examinée : `migration-cloudflare`; PR #1 ouverte, brouillon, non fusionnée, tête `a8bb39695ea9d8fac7923acbc207b561e1228339`, `mergeable=false`.
- Documents de gouvernance relus : `AGENTS.md`, `NOTES.md`, `docs/AGENTS_PRODUCTION.md`. Les règles interdisent toute écriture sur `main`, toute intervention sur Lovable et toute mise en production sans GO/accord.
- GitHub Actions au commit de tête (événement push) : workflows « Agents Codex - contrôle de préparation » run **46445071832** et « Vérifier l'aperçu Cloudflare connecté à Supabase » run **46445071992** : **SUCCESS**. Aucun run associé à ce SHA n'a été retourné pour l'événement pull_request ; le statut combiné ne retourne aucun status externe. Ces succès ne prouvent pas les parcours Auth/RLS/métier.
- Supabase `xuvaihwygkcwriqfnkbg` : statut API **INACTIVE**. Security Issues Advisor répond `unavailable` avec motif `project_not_active` ; aucun audit sécurité actuel ne peut être considéré comme propre. Aucune restauration déclenchée : son coût/impact n'a pas été confirmé par un devis actuel.
- Cloudflare (compte Primary) : Worker `trade-in-pro` inspecté en lecture seule. `nodejs_compat` activé ; bindings publics `SUPABASE_URL` vers la cible et `SUPABASE_PUBLISHABLE_KEY` présents. Inventaire des secrets du Worker : **aucun secret** ; en particulier aucune liaison `SUPABASE_SERVICE_ROLE_KEY`. Sous-domaine workers.dev désactivé, aperçus activés. Les paramètres du Worker de base ne prouvent pas l'état des bindings propres à la Preview.
- Tickets #2 à #7 restent ouverts. P0 non levés : login réel et récupération Auth avec compte de test, isolation JWT/RLS multi-boutiques, delta final source Lovable → cible (gel/sauvegarde/idempotence), parcours métier authentifiés. La cible étant inactive, les tests DB/Auth sont bloqués.
- **GO/NO-GO : NO-GO inchangé.** Les cinq relectures complètes et les six sous-agents Codex ne sont pas exécutés dans cette session. Aucun correctif applicatif justifié par les contrôles lecture seule.
- Aucun SQL, compte, secret, binding, route, ressource Lovable ou ressource de production modifié ; aucune restauration, suppression, fusion, publication ou dépense effectuée.


## Contrôle GO/NO-GO du 20 décembre 2026

| Critère | Verdict | Preuve / réserve |
| --- | --- | --- |
| Documents, tickets #2 à #7 et PR #1 consultés | PASSÉ | Lecture GitHub sur migration-cloudflare, tête b2346bb76b089e2ab11e32706d24ce5e8e7b1b06 |
| CI Agents Codex - contrôle de préparation | PASSÉ (workflow seulement) | [Run 50498387306](https://github.com/sam-make/trade-in-pro/actions/runs/50498387306) ; ne prouve pas l'exécution des six sous-agents Codex |
| Smoke Preview Cloudflare vers Supabase | ÉCHEC | [Run 50498387278](https://github.com/sam-make/trade-in-pro/actions/runs/50498387278) ; quatre routes SSR HTTP 200, puis échec DNS curl (6) Could not resolve host sur l'hôte Supabase |
| Supabase cible | NO-GO / INACTIVE | État API de gestion confirmé le 20/12/2026 ; SQL, Auth et Security Advisor indisponibles |
| Auth réelle et récupération | NON VÉRIFIÉ | Aucun login contrôlé, aucun parcours e-mail réel |
| RLS/JWT et isolation entre boutiques | NON VÉRIFIÉ | Aucun test avec JWT de deux boutiques ; impossible tant que la cible est inactive |
| Delta Lovable, gel, sauvegarde et rollback | NON VÉRIFIÉ | Aucun accès source ni rapprochement final exécuté |
| Tests métier et ergonomie mobile authentifiée | NON VÉRIFIÉ | Les tests CI existants ne remplacent pas les scénarios réels |
| Autorisation de fusion / bascule publique | NON ACQUISE | PR #1 en brouillon, non fusionnée ; déploiement public interdit |

Décision : NO-GO maintenu. Ne pas masquer l'échec réseau du smoke test : il constitue un signal réel d'indisponibilité de la cible. Reprendre le contrôle après remise en service de Supabase, sans présumer de son coût. Aucun changement de base, Lovable, production ou configuration Cloudflare.


## GO/NO-GO — 21 décembre 2026 — contrôle autonome

| Critère | Verdict | Preuve / réserve |
| --- | --- | --- |
| Gouvernance, branche et PR #1 | PASSÉ / NO-GO | HEAD `f79c7ec6206d4d34f6192ca2ecc25817eecfc7fe`, branche `migration-cloudflare`; PR ouverte, brouillon, non fusionnée, `mergeable=false`. |
| Workflow Agents | PASSÉ (contrat CI uniquement) | [Run 51087298202](https://github.com/sam-make/trade-in-pro/actions/runs/51087298202). Ne prouve pas l'exécution des six sous-agents Codex. |
| Smoke Preview Cloudflare | ÉCHEC | [Run 51087298215](https://github.com/sam-make/trade-in-pro/actions/runs/51087298215) : quatre routes SSR HTTP 200 ; échec DNS `curl: (6) Could not resolve host` sur l'hôte Supabase ; étapes navigateur ignorées. |
| Supabase cible | NO-GO / INACTIVE | API de gestion `get_project` confirme `INACTIVE` le 21/12/2026 ; SQL, Auth et Security Advisor indisponibles. |
| Auth réelle | NON VÉRIFIÉ / BLOQUÉ | Aucun login ou reset réel testable tant que Supabase est inactive. |
| RLS/JWT multi-boutiques | NON VÉRIFIÉ / BLOQUÉ | Aucun test avec JWT contrôlés ; Advisor inaccessible. |
| Delta Lovable → cible, sauvegarde et rollback | NON VÉRIFIÉ | Aucun accès source ni rapprochement final ; ne pas synchroniser ni geler sans procédure approuvée. |
| Parcours métier / mobile authentifié | NON VÉRIFIÉ | Le smoke SSR ne remplace pas les tests métier ; les étapes navigateur ont été ignorées après le blocage réseau. |
| Autorisation de fusion / déploiement public | NON ACQUISE | Aucun GO collectif ni accord explicite ; déploiement public interdit. |

**Décision : NO-GO maintenu.** Aucun correctif applicatif, SQL, secret, ressource Lovable ou configuration Cloudflare modifié. Aucune restauration Supabase, dépense, suppression, fusion ou publication publique.

## GO/NO-GO — 22 décembre 2026 — contrôle autonome

| Critère | Verdict | Preuve / réserve |
| --- | --- | --- |
| Gouvernance, tickets #2 à #7 et PR #1 | PASSÉ / NO-GO | Documents relus sur `migration-cloudflare`; six tickets ouverts ; PR #1 ouverte, brouillon, non fusionnée. |
| Supabase cible | NO-GO / INACTIVE | Management API `get_project` confirme `INACTIVE` le 22/12/2026 ; SQL/Auth/Advisor indisponibles. |
| Restauration sans coût | NON ÉTABLI | Documentation officielle : fenêtre de restauration 90 jours ; les projets pausés ne facturent pas le compute pendant la pause, mais la remise en service ne constitue pas une garantie de coût nul. Aucun restore déclenché. |
| GitHub Actions Agents | PASSÉ (contrat CI seulement) | [Run 51087298202](https://github.com/sam-make/trade-in-pro/actions/runs/51087298202). Ne prouve pas l'exécution des six sous-agents. |
| Smoke Preview Cloudflare | ÉCHEC | [Run 51087298215](https://github.com/sam-make/trade-in-pro/actions/runs/51087298215) : le job HTTP/SSR échoue à l'étape d'attente/contrôle des URLs ; les étapes Playwright sont ignorées. Aucun parcours Auth validé. |
| Cloudflare Worker | PARTIEL | Diagramme API consulté le 22/12 ; Preview activée, workers.dev public désactivé. L'état des bindings de Preview et les flux métier ne sont pas prouvés par le diagramme. |
| Auth réelle | NON VÉRIFIÉ / BLOQUÉ | Projet Supabase inactif ; aucun login/reset réel. |
| RLS/JWT multi-boutiques | NON VÉRIFIÉ / BLOQUÉ | Aucun test avec JWT de deux boutiques ; Security Advisor inaccessible. |
| Delta Lovable → cible, sauvegarde et rollback | NON VÉRIFIÉ | Aucun accès source ni rapprochement final ; aucun gel/synchronisation déclenché. |
| Tests métier et UX mobile authentifiés | NON VÉRIFIÉ | Le smoke SSR ne remplace pas les scénarios métier et navigateur authentifiés. |
| Autorisation de fusion / déploiement public | NON ACQUISE | Aucun GO collectif ni accord explicite ; déploiement public interdit. |

**Décision : NO-GO.** Prochaine action : vérifier dans le dashboard Supabase la fenêtre restante de restauration et les quotas/conditions de compute de l'organisation ; ne restaurer que si le coût nul est établi. Puis relancer Advisor, tests Auth/RLS et parcours métier. Aucun changement de base, Lovable, production ou configuration Cloudflare.


## GO/NO-GO — 23 décembre 2026 — contrôle autonome

| Critère | Verdict | Preuve / réserve |
| --- | --- | --- |
| Gouvernance, tickets #2 à #7 et PR #1 | PASSÉ / NO-GO | HEAD contrôlé `912be29ca61e10aa0aa74cf51f0a7ad59b68bc33`; PR #1 ouverte, brouillon, non fusionnée, `mergeable=false`; six tickets ouverts. |
| CI Agents | PASSÉ (contrat CI uniquement) | [Run 51087422856](https://github.com/sam-make/trade-in-pro/actions/runs/51087422856). Ne prouve pas les six sous-agents. |
| Smoke Preview Cloudflare | ÉCHEC | [Run 51087423018](https://github.com/sam-make/trade-in-pro/actions/runs/51087423018). Le workflow Preview est rouge ; aucune validation Auth réelle n'en découle. |
| Supabase cible | NO-GO / INACTIVE | Management API `get_project` le 23/12/2026 : `INACTIVE`; SQL, Auth et Advisor indisponibles. |
| Restauration sans coût | NON ÉTABLI | Documentation mise à jour 22/09/2026 : restauration possible jusqu'à 1 an ; Free restore limité à DB ≤1 GB, quota DB Free 500 MB. Taille de la base inactive inconnue ; aucun restore déclenché. |
| Auth réelle | NON VÉRIFIÉ / BLOQUÉ | Aucun login/reset réel possible sur la cible inactive. |
| RLS/JWT multi-boutiques | NON VÉRIFIÉ / BLOQUÉ | Aucun test avec JWT de deux boutiques ; Advisor inaccessible. |
| Delta Lovable → cible, sauvegarde et rollback | NON VÉRIFIÉ | Aucun rapprochement final ni gel/synchronisation déclenché. |
| Tests métier et UX mobile authentifiés | NON VÉRIFIÉ | Aucun parcours réel authentifié exécuté. |
| Fusion / déploiement public | NO-GO | Aucun GO collectif ni accord explicite ; PR non fusionnée et production non déployée. |

**Décision : NO-GO maintenu.** Ne pas reprendre l'ancienne mention « restauration 90 jours » : la documentation Supabase courante indique jusqu'à un an. Cette fenêtre ne garantit pas à elle seule l'éligibilité Free ni l'absence de dépassement de quota. Avant toute restauration, il faut établir l'éligibilité (notamment taille DB ≤1 GB) et le risque de dépassement du quota Free de 500 MB. Aucun changement de base, Lovable, configuration Cloudflare ou production.


## GO/NO-GO — 24 décembre 2026 — contrôle autonome

| Critère | Verdict | Preuve / réserve |
| --- | --- | --- |
| Gouvernance, tickets #2 à #7, PR #1 | PASSÉ / NO-GO | Trois documents relus sur `migration-cloudflare`; six tickets ouverts ; PR #1 ouverte, brouillon, non fusionnée. |
| Supabase cible | NO-GO / INACTIVE | Management API `get_project` du 24/12/2026. SQL/Auth/Advisor non disponibles. |
| Cloudflare Worker | PARTIEL | Diagramme API du 24/12 : Preview activée, workers.dev public désactivé, logs/traces désactivés. Aucune preuve d'Auth ou de fonctionnement DB. |
| GitHub Actions au HEAD courant | NON VÉRIFIÉ | Aucun run associé à la tête candidate n'a été retourné par la recherche effectuée ; ne pas réutiliser les anciens runs comme preuve actuelle. |
| Restauration sans coût | NON ÉTABLI | Documentation officielle : fenêtre jusqu'à 1 an ; reprise Free conditionnée notamment à DB <= 1 GB, quota DB Free 500 MB. Taille de la cible inconnue. Aucun restore déclenché. |
| Auth réelle | BLOQUÉ / NON VÉRIFIÉ | Cible inactive ; aucun login/reset contrôlé. |
| RLS/JWT multi-boutiques | BLOQUÉ / NON VÉRIFIÉ | Aucun test avec JWT de deux boutiques ; Advisor inaccessible. |
| Delta Lovable → cible, sauvegarde et rollback | NON VÉRIFIÉ | Pas de comparaison finale, gel ni synchronisation. |
| Tests métier et UX mobile authentifiés | NON VÉRIFIÉ | Aucun parcours réel authentifié exécuté. |
| Fusion / déploiement public | NO-GO | Aucun GO collectif ni accord explicite. |

**Décision : NO-GO maintenu.** Prochaine étape : établir l'éligibilité et le quota de la base inactive dans Supabase avant toute restauration ; puis relancer Advisor, Auth/RLS et tests métier. Aucun changement de base, Lovable, configuration Cloudflare ou production.


### Complément GO/NO-GO — CI du 24/12/2026

| Commit | Agents | Preview | Diagnostic |
| --- | --- | --- | --- |
| `42f7ba49d483e4875f3244c29da1cef7567bfc8a` | [51608107882](https://github.com/sam-make/trade-in-pro/actions/runs/51608107882) SUCCESS | [51608107860](https://github.com/sam-make/trade-in-pro/actions/runs/51608107860) FAILURE | Échec DNS `curl: (6) Could not resolve host: xuvaihwygkcwriqfnkbg.supabase.co` dans le job HTTP SSR/Auth. |
| `72145597c43948b1c12179880d4ea8806540e02a` | [51608115275](https://github.com/sam-make/trade-in-pro/actions/runs/51608115275) SUCCESS | [51608115189](https://github.com/sam-make/trade-in-pro/actions/runs/51608115189) FAILURE | Preview rouge ; aucune validation Auth/RLS/métier. |

Le workflow Agents confirme uniquement les gardes CI. La cible Supabase est toujours INACTIVE ; Auth/RLS et parcours métier restent BLOQUÉS/NON VÉRIFIÉS. **NO-GO maintenu.**


## Contrôle autonome du 25 décembre 2026 — revalidation connecteurs et CI

- Gouvernance relue sur `migration-cloudflare` : `AGENTS.md`, `NOTES.md`, `docs/AGENTS_PRODUCTION.md`. Tickets #2 à #7 consultés : tous ouverts ; PR #1 ouverte, brouillon, non fusionnée.
- Supabase Management API `get_project` : cible `xuvaihwygkcwriqfnkbg` toujours `INACTIVE`. Aucun SQL/Auth/Advisor n'a été exécuté ; restauration non déclenchée car la taille DB et l'éligibilité Free de cette cible inactive ne sont pas établies.
- Documentation Supabase consultée le 25/12 : restauration possible jusqu'à 1 an ; sur Free, la reprise est conditionnée notamment à une DB <= 1 GB, alors que le quota Free DB indiqué est 500 MB. Ces limites ne prouvent pas l'éligibilité de cette base ni l'absence de dépassement. Références : https://supabase.com/docs/guides/platform/free-project-pausing ; https://supabase.com/docs/guides/platform/project-transfer/pause-project ; https://supabase.com/kb/faqs/platform/database-only-cost ; https://supabase.com/docs/guides/platform/billing-on-supabase.
- Cloudflare Worker `trade-in-pro` : diagramme API consulté en lecture seule le 25/12. Une Preview est activée et le hostname workers.dev public est désactivé ; le diagramme ne valide ni les identifiants de Preview, ni Auth, RLS/JWT ou les parcours métier. Aucun réglage Cloudflare modifié.
- GitHub Actions : pour le dernier commit documentaire référencé dans le suivi (`72145597c43948b1c12179880d4ea8806540e02a`), push Agents run [51608115275](https://github.com/sam-make/trade-in-pro/actions/runs/51608115275) = SUCCESS et Preview run [51608115189](https://github.com/sam-make/trade-in-pro/actions/runs/51608115189) = FAILURE. Aucun run pull_request retourné pour ce SHA. Le job Preview échoue à l'étape d'attente/contrôle HTTP SSR ; Playwright PC/mobile est ignoré. Le succès Agents valide le contrat CI, pas l'exécution des six sous-agents Codex.
- P0 : authentification réelle BLOQUÉE par l'inactivité de la cible ; RLS/JWT et Advisor NON VÉRIFIABLES ; delta Lovable→cible, gel, sauvegarde et rollback NON VÉRIFIÉS ; parcours métier authentifiés NON VÉRIFIÉS. Les six sous-agents Codex n'ont pas été exécutés dans cette session.
- Décision : **NO-GO**. Aucun correctif applicatif sûr justifié par ces résultats. Aucun changement Lovable, SQL, compte, secret, binding, route ou ressource Cloudflare ; aucune restauration, suppression, fusion, publication ou dépense.


## GO/NO-GO — 26 décembre 2026 — contrôle autonome

| Critère | Verdict | Preuve / réserve |
| --- | --- | --- |
| Gouvernance, tickets #2 à #7, PR #1 | PASSÉ / NO-GO | HEAD contrôlé `95f7783f94ccd34c2dc832cac4b4ef282a7a35e5`; PR #1 ouverte, brouillon, non fusionnée, `mergeable=false`; six tickets ouverts. |
| CI Agents | PASSÉ (contrat CI uniquement) | [Run 51799127322](https://github.com/sam-make/trade-in-pro/actions/runs/51799127322). Ne prouve pas l'exécution des sous-agents Codex. |
| Smoke Preview Cloudflare | ÉCHEC | [Run 51799127378](https://github.com/sam-make/trade-in-pro/actions/runs/51799127378) : quatre routes SSR HTTP 200, puis erreur DNS Supabase `curl: (6) Could not resolve host`; Playwright PC/mobile ignoré. Journal du job consulté. |
| Supabase cible | NO-GO / INACTIVE | Management API `get_project` confirme `INACTIVE`. L'organisation est Free ; les trois projets listés sont tous inactifs. SQL/Auth/Advisor indisponibles. |
| Restauration gratuite | NON ÉTABLIE | Docs officielles : fenêtre jusqu'à un an ; restauration Free possible si DB <= 1 GB ; quota DB Free 500 MB ; Nano compute annoncé à 0 $. Taille et usage de la cible inconnus, donc coût nul/restriction non garantis. Aucun restore déclenché. |
| Auth réelle | BLOQUÉ / NON VÉRIFIÉ | Cible inactive ; aucun login/reset contrôlé. |
| RLS/JWT multi-boutiques | BLOQUÉ / NON VÉRIFIÉ | Aucun test avec JWT de deux boutiques ; Advisor inaccessible. |
| Delta Lovable → cible, sauvegarde et rollback | NON VÉRIFIÉ | Pas de comparaison finale, gel ni synchronisation. |
| Tests métier et UX mobile authentifiés | NON VÉRIFIÉ | Smoke SSR seulement ; Playwright ignoré après l'échec DNS. |
| Fusion / déploiement public | NO-GO | Aucun GO collectif ni accord explicite. |

**Décision : NO-GO maintenu.** Prochaine étape : établir la taille/éligibilité et le risque de dépassement Free de la cible inactive avant toute restauration. Puis relancer Advisor, Auth/RLS et les tests métier. Aucun changement de base, Lovable, configuration Cloudflare ou production.


## GO/NO-GO — 27 décembre 2026 — vérification indépendante des ressources

| Critère | Verdict | Preuve / réserve |
| --- | --- | --- |
| Gouvernance, tickets #2 à #7, PR #1 | PASSÉ / NO-GO | Trois documents relus ; six tickets consultés et ouverts ; PR #1 ouverte, brouillon, non fusionnée. HEAD `91e46fbfba1fcf4e54aa6e74f1fff9d7c58d3219`. |
| Historique de restauration initiale | PASSÉ (preuve historique du 20/11) | `NOTES.md` documente 24/24 tables métier, 538 lignes, 17 comptes Auth, 61 politiques RLS, 18 triggers et 4 politiques Storage restaurés/contrôlés. Ne prouve pas le delta final ni l'état actuel. |
| Supabase cible actuelle | NO-GO / INACTIVE | Management API `get_project` du 27/12 : `INACTIVE`. SQL/Auth/Advisor indisponibles. |
| Restauration sans coût | NON ÉTABLI | Docs : restauration jusqu'à un an ; seuil de restauration Free DB <= 1 GB ; quota DB Free 500 MB ; Nano compute annoncé à 0 $. Taille/usage réel inconnus : aucun coût nul ni absence de restriction ne peut être garanti. Aucun restore déclenché. |
| CI Agents | PASSÉ (contrat CI uniquement) | [Run 51967213044](https://github.com/sam-make/trade-in-pro/actions/runs/51967213044) SUCCESS. Ne prouve pas l'exécution des six sous-agents Codex. |
| Smoke Preview Cloudflare | ÉCHEC | [Run 51967213094](https://github.com/sam-make/trade-in-pro/actions/runs/51967213094) FAILURE ; quatre routes SSR HTTP 200 puis erreur DNS Supabase ; Playwright PC/mobile ignoré. |
| Worker Cloudflare | CONFIGURATION INSPECTÉE | Diagramme API du 27/12 : Preview activée, workers.dev public désactivé, version inchangée depuis le 20/11, logs/traces désactivés. Pas de preuve de connexion DB/Auth. |
| Auth réelle | BLOQUÉ / NON VÉRIFIÉ | Aucun login/reset navigateur réel ; cible inactive. |
| RLS/JWT multi-boutiques | NON VÉRIFIÉ ACTUELLEMENT | Contrôles SQL initiaux documentés le 20/11 ; pas de revalidation possible aujourd'hui, Advisor indisponible. |
| Delta Lovable → cible, gel, export et rollback | NON VÉRIFIÉ | Les empreintes du snapshot initial ne remplacent pas un delta final postérieur au gel. Source Lovable non touchée. |
| Tests métier et UX mobile authentifiés | NON VÉRIFIÉ | Playwright ignoré après échec réseau ; pas de parcours réel authentifié. |
| Fusion / déploiement public | NO-GO | Aucun GO collectif ni accord explicite. |

**Décision : NO-GO maintenu.** Ne pas confondre restauration initiale du 20/11 avec état actuel ou bascule finale. Prochaine étape : vérifier la taille et l'usage de la cible inactive, sans restauration ni dépense ; après confirmation du coût nul seulement, restaurer et refaire les audits Auth/RLS/métier. Aucun changement de Lovable, SQL, secret, configuration Cloudflare ou production.


### Complément post-commit — 27 décembre 2026
| Commit | Agents | Preview |
| --- | --- | --- |
| `d4841b873ca8072620e1014d72200f16aa10ee88` | [52127755919](https://github.com/sam-make/trade-in-pro/actions/runs/52127755919) SUCCESS | [52127755966](https://github.com/sam-make/trade-in-pro/actions/runs/52127755966) FAILURE |
| `27bb4cfb4ed0cfc6665b6a06c74667a5d170a99f` | [52127759291](https://github.com/sam-make/trade-in-pro/actions/runs/52127759291) SUCCESS | [52127759334](https://github.com/sam-make/trade-in-pro/actions/runs/52127759334) FAILURE |

Le workflow Agents valide uniquement le contrat/gardes CI. Les échecs Preview sont cohérents avec la cible inactive ; le journal détaillé du run précédent 51967213094 a confirmé quatre routes SSR HTTP 200 puis l'échec DNS Supabase, sans exécuter Playwright. Ne pas présenter ce journal du 26/12 comme un journal détaillé des runs du 27/12.

Risque sécurité historique à rouvrir dès que Supabase est accessible : Advisor du 20/11 = 1 INFO + 3 WARN ; 12 fonctions SECURITY DEFINER inspectées, 10 précédemment exécutables par anon/authenticated, deux fonctions seed ensuite restreintes. Nouvel Advisor, revue des GRANT et test négatif multi-boutiques obligatoires. **NO-GO maintenu.**


## Contrôle GO/NO-GO — 2026-12-28

| Critère | Verdict | Preuve / réserve |
| --- | --- | --- |
| Gouvernance, tickets #2 à #7, PR #1 | PASSÉ / NO-GO | Trois documents relus ; six tickets ouverts ; PR #1 ouverte, brouillon, non fusionnée, HEAD `75f9eccffd6ca16d3fe614a14754631941ad0da4`. |
| CI Agents | PASSÉ (contrat CI uniquement) | [Run 52127835876](https://github.com/sam-make/trade-in-pro/actions/runs/52127835876). Ne prouve pas l'exécution des six sous-agents. |
| Preview Cloudflare | ÉCHEC | [Run 52127835882](https://github.com/sam-make/trade-in-pro/actions/runs/52127835882) = FAILURE. Aucun run pull_request retourné pour le SHA. Diagnostic détaillé non relu sur ce run. |
| Supabase cible | NO-GO / INACTIVE | Management API du 28/12 ; trois projets listés dans l'organisation, tous INACTIVE. |
| Security Advisor / health | NON DISPONIBLE | API Issues retourne checks security/performance/health `unavailable`, cause `project_not_active`. Ne pas interpréter `issues: []` comme PASS. |
| Restauration sans coût | NON ÉTABLIE | Docs : restauration jusqu'à un an ; condition Free DB <= 1 GB ; quota DB Free 500 MB. Taille/usage réel inconnus ; aucun restore déclenché. |
| Auth réelle | BLOQUÉE / NON VÉRIFIÉE | Cible inactive ; aucun login/reset réel. |
| RLS/JWT multi-boutiques | NON VÉRIFIÉ | Aucun audit actuel ni test JWT possible. |
| Delta Lovable → cible, sauvegarde/rollback | NON VÉRIFIÉ | Pas de comparaison finale ni test de restauration. Lovable non consulté/modifié. |
| Tests métier authentifiés / mobile | NON VÉRIFIÉ | Aucun parcours réel authentifié validé. |
| Fusion / déploiement public | NO-GO | Aucun GO global ni accord explicite. |

**Décision : NO-GO maintenu.** Aucun changement de base, Lovable, secret, ressource Cloudflare ou production. Aucune dépense, restauration, suppression, fusion ou publication.


## GO/NO-GO — 29 décembre 2026 — contrôle direct des connecteurs

| Critère | Verdict | Preuve / réserve |
| --- | --- | --- |
| Gouvernance et PR | PASSÉ / NO-GO | Trois documents relus sur `migration-cloudflare`; tickets #2 à #7 consultés et ouverts ; PR #1 ouverte, brouillon, non fusionnée. |
| Actions au commit récent | NON VÉRIFIÉ | Recherche des runs `push` pour `7f9cbb17f48b895625ee4969d4d922fe0dcd4081` : aucun run retourné. Les runs historiques ne valent pas preuve pour ce commit. |
| Supabase cible | NO-GO / INACTIVE | Management API `get_project` du 29/12 : `xuvaihwygkcwriqfnkbg` INACTIVE, PostgreSQL 17.12, région eu-west-3. Trois projets de l'organisation, tous INACTIVE. SQL/Auth/Advisor indisponibles. |
| Coût de restauration Free | NON ÉTABLI | Documentation du 29/12 : Free = 2 projets actifs ; projets pausés exclus de la limite ; quota DB 500 MB ; tentative de restauration Free possible jusqu'à 1 GB ; Nano Free à 0 USD ; projets suspendus sans compute facturé. Taille DB/usage réel de la cible inconnus, donc aucune garantie d'absence de restriction. Aucun restore déclenché. |
| Cloudflare Worker | CONFIGURATION INSPECTÉE | Diagramme API du 29/12 à 15:14 UTC : Preview activée, workers.dev public désactivé, logs/traces désactivés. Aucun changement. Ne prouve pas Auth/DB/RLS. |
| Auth réelle | BLOQUÉE / NON VÉRIFIÉE | Cible inactive ; aucun login/reset réel. |
| RLS/JWT et Security Advisor | NON VÉRIFIÉS / INDISPONIBLES | Aucun contrôle actuel possible ; les contrôles historiques du 20/11 ne constituent pas une validation actuelle. |
| Delta Lovable → cible, sauvegarde/rollback | NON VÉRIFIÉ | Snapshot initial documenté (24 tables/538 lignes, 17 comptes Auth) ; aucun delta final postérieur au gel ni test de restauration. Lovable non consulté/modifié. |
| Tests métier authentifiés/mobile | NON VÉRIFIÉS | Aucun parcours réel authentifié exécuté. |
| Fusion / déploiement public | NO-GO | Aucun GO collectif ni accord explicite. |

**Décision : NO-GO maintenu.** Avant toute restauration, établir l'éligibilité Free, la taille/usage et l'absence de dépassement ou restriction. Après remise en service seulement : refaire Advisor, GRANT, RLS/JWT, Auth, delta de données, sauvegarde/rollback et tests métier. Aucun changement de base, Lovable, secret, configuration Cloudflare ou production ; aucune dépense, suppression, fusion ou publication.


### Complément CI du 29 décembre 2026

| Workflow | Résultat | Preuve |
| --- | --- | --- |
| Agents Codex — contrat/gardes | SUCCESS | [Run 52550167462](https://github.com/sam-make/trade-in-pro/actions/runs/52550167462). Ce workflow ne prouve pas l'exécution effective des six sous-agents spécialisés. |
| Preview Cloudflare / Supabase | FAILURE | [Run 52550167217](https://github.com/sam-make/trade-in-pro/actions/runs/52550167217). Journal du job relu : quatre routes SSR HTTP 200, puis échec DNS `curl: (6) Could not resolve host: xuvaihwygkcwriqfnkbg.supabase.co`; Playwright PC/mobile ignoré. |

Supabase Issues appelé directement le 29/12 : security, performance et health = `unavailable`, cause `project_not_active`. Ne pas interpréter `issues: []` comme un contrôle sans vulnérabilité. Auth/RLS/métier restent non validés. **NO-GO maintenu.**


### Vérification finale CI — 29 décembre 2026

| Workflow | Résultat | Preuve |
| --- | --- | --- |
| Agents | SUCCESS (contrat/gardes uniquement) | [Run 52550325956](https://github.com/sam-make/trade-in-pro/actions/runs/52550325956). |
| Preview | FAILURE | [Run 52550326277](https://github.com/sam-make/trade-in-pro/actions/runs/52550326277). Journal relu : quatre routes SSR HTTP 200, puis erreur DNS `curl: (6) Could not resolve host: xuvaihwygkcwriqfnkbg.supabase.co`; Playwright ignoré. |

**NO-GO maintenu.** Le workflow Agents ne prouve pas l'exécution des six sous-agents Codex ; l'HTTP 200 ne valide pas Auth. Aucun changement applicatif ni ressource externe.


## Vérification GO/NO-GO — 30 décembre 2026

| Contrôle | Résultat du 30/12 | Preuve / réserve |
|---|---|---|
| Supabase cible | **INACTIVE** | Management API ; région eu-west-3, PostgreSQL 17.12. |
| Security / performance / health | **UNAVAILABLE** | Supabase Issues retourne `project_not_active` pour les trois catégories ; liste vide non assimilable à PASS. |
| Auth réelle | **NO-GO** | Aucun login réel ; cible inactive. |
| RLS/JWT multi-boutiques | **NON VÉRIFIÉ** | SQL/Advisor indisponibles ; tests JWT impossibles. |
| Delta Lovable → cible / sauvegarde / rollback | **NON VÉRIFIÉ** | Aucun accès en lecture exploitable à la cible inactive ; source Lovable non touchée. |
| Smoke Preview | **FAIL** | [Run 52550326277](https://github.com/sam-make/trade-in-pro/actions/runs/52550326277), job [162590662303](https://github.com/sam-make/trade-in-pro/actions/runs/52550326277) : 4 routes SSR HTTP 200 puis échec DNS Supabase ; Playwright ignoré. |
| Agents CI | **SUCCESS — portée limitée** | [Run 52550325956](https://github.com/sam-make/trade-in-pro/actions/runs/52550325956) : contrat/gardes CI, pas preuve d'exécution des six sous-agents. |
| Cloudflare | **Inspection seule** | Preview activée, workers.dev public désactivé ; aucun changement. |
| Fusion / publication publique | **INTERDITES** | PR #1 reste ouverte en brouillon ; aucun accord explicite de bascule. |

**Décision : NO-GO maintenu.** Aucun correctif applicatif sûr n'est justifié par les preuves actuelles. Aucun changement Lovable, SQL, secret, binding, route, ressource, restauration ou dépense. Prochaine étape : établir taille/usage et éligibilité Free de la base inactive sans la réactiver ; ensuite seulement relancer les contrôles sécurité, Auth/RLS et métier.


## GO/NO-GO — contrôle du 1er janvier 2027

| Critère | Verdict | Preuve / réserve |
|---|---|---|
| Gouvernance | PASSÉ / NO-GO | Trois documents relus sur `migration-cloudflare`; tickets #2 à #7 consultés ; PR #1 ouverte, brouillon, non fusionnée. |
| CI au HEAD documentaire | NON VÉRIFIÉ | Aucun run `push` ni `pull_request` retourné pour le SHA suivi `d52f4f823a492960c753e750b5ed2287f2313983`. Dernières preuves historiques : Agents 52550325956 SUCCESS (contrat/gardes uniquement), Preview 52550326277 FAILURE. |
| Smoke Preview | FAIL HISTORIQUE | Job 162590662303 : quatre routes SSR HTTP 200, puis erreur DNS Supabase ; Playwright PC/mobile ignoré. |
| Supabase cible | NO-GO / INACTIVE | Management API du 01/01 : PostgreSQL 17.12, région eu-west-3. |
| Security / performance / health | UNAVAILABLE | Supabase Issues du 01/01 retourne `project_not_active` pour les trois catégories ; liste vide non assimilable à PASS. |
| Restauration Free / coût | NON ÉTABLI | Documentation du 01/01 : reprise Free possible si DB ≤1 GB ; quota d'usage DB Free 500 MB ; pause sans compute facturé. Taille/usage réel inconnus ; aucune restauration déclenchée. |
| Cloudflare Worker | INSPECTÉ EN LECTURE SEULE | Diagramme API du 01/01 à 14:51 UTC ; Preview activée, workers.dev désactivé. Aucun changement. Ne prouve ni Auth ni RLS. |
| Auth réelle | BLOQUÉE | Cible inactive ; aucun login/reset réel. |
| RLS/JWT | NON VÉRIFIÉ | SQL/Advisor indisponibles ; tests d'isolation impossibles. |
| Delta Lovable → cible / sauvegarde / rollback | NON VÉRIFIÉ | Aucun delta final ni test de restauration vérifié ; Lovable non consulté/modifié. |
| Tests métier authentifiés/mobile | NON VÉRIFIÉS | Aucun parcours réel authentifié exécuté. |
| Fusion / déploiement public | NO-GO | PR #1 non fusionnée ; aucun accord explicite de bascule. |

**Décision : NO-GO maintenu.** Aucun correctif applicatif sûr justifié par les contrôles du 01/01. Aucun changement Lovable, SQL, secret, binding, route, ressource, restauration ou dépense. Prochaine étape : établir taille/usage et éligibilité Free sans réactiver la base ; ensuite seulement refaire Advisor, GRANT/RLS/JWT, Auth, delta de données, sauvegarde/rollback et tests métier.


### Complément CI post-documentation — 01/01/2027

| Workflow | Résultat | Preuve |
|---|---|---|
| Agents — contrat/gardes | SUCCESS | [Run 53154524099](https://github.com/sam-make/trade-in-pro/actions/runs/53154524099), job 164601019150. Ne prouve pas l'exécution des six sous-agents. |
| Preview Cloudflare / Supabase | FAILURE | [Run 53154524066](https://github.com/sam-make/trade-in-pro/actions/runs/53154524066), job 164601018945 : quatre routes SSR HTTP 200 puis erreur DNS Supabase ; Playwright PC/mobile ignoré. |

**NO-GO maintenu.** La nouvelle CI confirme le blocage de résolution vers la cible inactive ; aucun correctif applicatif sûr n'est justifié. Auth, RLS/JWT, delta de données et tests métier restent non validés.


## Reprise complète — GO/NO-GO reconstruit au 01/01/2027 (19:44 Europe/Paris)

### État GitHub et divergence
- Documents relus : AGENTS.md, NOTES.md, ce document ; tickets #2 à #7 et PR #1 relus. PR #1 est ouverte, draft, non fusionnée, mergeable=false, head 258728cac0e9bfb1b485e78ebfb11bf48f3c9f79, base 54b3a729d25e8766c5b855bf67482cc1ebd915ad.
- Comparaison avec le commit observé sur main 7f9cbb17f48b895625ee4969d4d922fe0dcd4081 : branches divergentes ; main a 7 commits absents de la PR, la PR a 212 commits absents de main. Aucune fusion/rebase automatique. La valeur mergeable=false reste un blocage de revue/intégration.
- CI push du head : Agents [53154577460](https://github.com/sam-make/trade-in-pro/actions/runs/53154577460) SUCCESS (contrat/gardes uniquement) ; Preview [53154577376](https://github.com/sam-make/trade-in-pro/actions/runs/53154577376) FAILURE. Aucun run pull_request retourné pour ce SHA. Job [164601189715](https://github.com/sam-make/trade-in-pro/actions/runs/53154577376) : quatre routes SSR HTTP 200, échec DNS Supabase, Playwright ignoré.

### Revue statique
- Auth middleware : Bearer JWT requis ; claims validés côté serveur ; business_access_allowed appelé via client utilisateur. Statique seulement, aucun login réel.
- Estimation : lectures via client utilisateur/RLS, écritures via client service-role. Le shop_id est dérivé du profil lu sous JWT ; ce chemin privilégié doit être testé avec deux boutiques et tentatives croisées avant validation. Aucun défaut démontré statiquement, aucune correction appliquée.
- Les anciens fichiers d'environnement retirés de la branche restent dans l'historique Git antérieur selon NOTES. Revue/rotation des credentials concernés à faire via le propriétaire ; aucune valeur n'est reproduite ici.

### Statut des cinq relectures obligatoires
| Axe | Verdict | Preuve / réserve |
|---|---|---|
| Sécurité | NON VÉRIFIÉ | Supabase inactive ; Advisor indisponible ; tests JWT croisés et revue des GRANT SECURITY DEFINER à reprendre. |
| Qualité | PARTIEL | Succès Agents = contrôle du contrat ; pas de preuve complète de lint/types/build sur le head dans cette exécution. |
| Tests | NON VÉRIFIÉ | Smoke Preview échoue avant Playwright ; pas de parcours Auth/métier réel. |
| Base de données | NON VÉRIFIÉ | Snapshot initial documenté, mais pas de delta final ni sauvegarde/restore testée. |
| Réparateur / UX | NON VÉRIFIÉ | Aucun navigateur authentifié PC/mobile exécuté ; Playwright ignoré. |

### Tableau GO/NO-GO
| Critère | État |
|---|---|
| Auth réelle, récupération et comptes existants | BLOQUÉ / NON VÉRIFIÉ |
| RLS/JWT, fonctions SECURITY DEFINER, privilèges | NON VÉRIFIÉ ; Advisor indisponible |
| Delta Lovable → cible, gel et idempotence | NON VÉRIFIÉ |
| Sauvegarde et rollback testés | NON VÉRIFIÉ |
| Devis, clients, réparations, factures, REP/FA | NON VÉRIFIÉ de bout en bout |
| Tests navigateur PC/mobile authentifiés | NON VÉRIFIÉ |
| CI Agents | PASS limité au contrat/gardes |
| CI Preview | FAIL — DNS Supabase |
| PR #1 / intégration | DRAFT, mergeable=false, non fusionnée |
| Approbation de bascule | NON ACQUISE |

Décision : NO-GO. Supabase Management API confirme xuvaihwygkcwriqfnkbg INACTIVE ; security/performance/health sont unavailable (project_not_active). Taille/usage DB non établis, donc restauration gratuite non démontrée. Aucune restauration, SQL d'écriture, intervention Lovable, dépense, suppression, modification de secret/configuration Cloudflare, fusion ou publication. Prochaine étape : établir taille/usage/éligibilité Free par lecture de facturation non destructive ; ne restaurer que si coût nul démontré. Après activation, exécuter les cinq relectures et les six agents Codex dans une session Codex réelle ; ne jamais présenter leur exécution comme faite sans rapports.
