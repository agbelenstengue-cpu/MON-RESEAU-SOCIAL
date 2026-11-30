# Guides utilisateurs par rôle, AH2 Gestion

Par défaut, le logiciel **s'ouvre directement** (après le logo animé, qu'un toucher permet de passer) sur le compte du comptable, sans identifiant ni mot de passe. Le comptable peut exiger une connexion par personne dans Paramétrage ; chacun a alors son identifiant, un mot de passe sur PC et un code court sur téléphone. Toute action est tracée : qui, quand, sur quel appareil.

Sur tous les écrans :

- le **bouton (+)** donne accès aux actions rapides : encaissement, patient, versement, dépense ;
- la **loupe** cherche un patient, un reçu ou un donateur ;
- le **menu du compte** permet de passer en mode clair ou sombre, de régler la taille du texte et, en démonstration, de **quitter la démonstration** ;
- l'**accueil** regroupe les gestes du jour : encaisser, examen de laboratoire, dépense ou achat, servir les remèdes, compte rendu du soir, statistiques ;
- sur téléphone, la barre du bas donne **Accueil, Encaisser, Labo, Dépenses** et **Plus** pour le reste ;
- chaque document (reçu, rapport, état) s'**affiche** dans le logiciel, puis s'**enregistre** (Téléchargements ou autre dossier), se **partage** (WhatsApp, e-mail) ou s'**imprime**. Une copie reste dans **Mes documents**.

## Nouveautés de la version 1.0

- **Installation** : votre nom d'utilisateur et votre mot de passe, choisis par vous ; plus de code « PC1 ».
- **Entête de l'entreprise** sur tous les documents (Medical Center et ONG).
- **Personnel et paie** : le personnel est enregistré d'office avec les matricules H2H ; le responsable en tête (Rev. Peter NILLONG pour le Medical Center, NJAPCHA Clément pour l'ONG). Chaque salarié peut passer du Medical Center à l'ONG, et tout est modifiable (nom, matricule, salaire, CNI). Calcul du mois avec **sanctions** et **retenue sur dette** ; **État des salaires** au format « Personnel Salaries statement » ; paiement de chacun ou de tous, avec le moyen de paiement ; « Annuler et refaire » tant que rien n'est payé. Cotisations à 0 %.
- **Caisse** : plus aucun blocage faute d'argent en caisse. « **Ajuster au montant réel** » : vous comptez la caisse (ou lisez le relevé), le logiciel régularise l'écart et le contrôle commence à partir de ce jour. « **Transfert Medical Center et ONG** » pour la caisse commune (compte de liaison 4671).
- **Ventes de produits et services** : miel (bouteille d'un litre), remèdes, produits traditionnels et services (massages…) dans la même vente ; le stock diminue et l'argent entre en caisse, banque ou mobile money. Ajout de produits et des prix, entrée en stock (achat, production, stock de départ), **fiche de stock**, **relevé des ventes** du jour ou du mois.
- **Relevés à la demande**, journaliers ou mensuels, autant de fois que voulu (Relevés journaliers).
- **Import depuis Sage** (Comptabilité › Écritures) : fichier texte ou CSV exporté de Sage ; aperçu, puis import à la date de chaque écriture.
- **Pièce jointe facultative** pour les dépenses.

## Gestes du quotidien

- **Laboratoire** : *Nouvel examen* : client divers (nom facultatif) ou patient enregistré, cocher les examens, mode de paiement, *À réaliser* ou *Déjà réalisé*. *Examens du jour* : suivi demandé, réalisé, résultat remis (flèche). *Liste et prix des examens* : ajouter, renommer, changer le prix (à partir d'aujourd'hui, le passé ne change pas), retirer. *Réactifs* : réception et réactifs utilisés.
- **Dépenses et achats** : toucher la nature (électricité, eau, carburant, loyer…), saisir le montant : le compte est trouvé tout seul. *Achat simple* ou *Achat pour le stock* (payé comptant ou à crédit). Les **dépenses répétitives** (loyer, abonnements) sont rappelées chaque mois avec un bouton *Payer*.
- **Remèdes AE, SE** : entrée en litres (taille du bidon libre) par *Achat pour le stock › Pharmacie traditionnelle*. *Désintoxication › Servir les remèdes du jour* : tous les patients présents sont cochés à 1 litre (modifiable), un seul *Enregistrer*. Le coût est compris dans l'abonnement et figure sur la fiche de suivi. Le prix du litre se change dans *Programmes et prix du litre* (comptable), daté et tracé.
- **Abonnement de désintoxication** : sur la fiche du patient, carte *Abonnement* › *Modifier* (motif obligatoire, tracé). Le montant des programmes se change dans *Désintoxication › Programmes et prix du litre*.
- **Fiche de suivi** du patient interné (désintoxication ou hospitalisation) : tout ce qui a été donné jour par jour, versements, reste dû, coût réel comparé à l'abonnement. Imprimable à tout moment.
- **Compte rendu du soir** : bouton de l'accueil. Le logiciel prépare l'activité de chaque service, les dépenses, les caisses, la désintoxication, l'hospitalisation et les alertes ; le comptable ajoute ses **observations** puis *Envoyer (WhatsApp…)*.
- **Reprise des mois passés** (comptable) : icône calendrier en haut ; choisir la date. Un bandeau orange rappelle la date de saisie. Chaque opération garde sa date et l'heure réelle de saisie (état *Contrôle › Saisies à une date passée*). Les journées clôturées restent protégées.
- **Changement d'année** : rien à faire pour continuer à saisir ; la numérotation repart par année. Dans *Rapports*, le choix **Exercice** donne l'année voulue. La clôture de l'exercice (comptabilité) passe les à-nouveaux.
- **Statistiques** : courbes recettes et charges, fréquentation, répartitions par service et par nature ; export PDF et Excel.
- **Contrôle** (Rapports) : annulations, gratuités et remises, écarts de caisse, changements de prix et de paramètres, saisies à une date passée, journal d'audit filtrable ; tous imprimables.

---

## Caissier

**Encaisser un acte**

1. Ouvrez **Caisse** (ou le bouton (+) puis *Nouvel encaissement*).
2. Choisissez le patient. C'est facultatif si l'acte est payé comptant.
3. Choisissez le service, puis cochez les actes. Le total se calcule tout seul.
4. Choisissez le mode de paiement :
   - **Mobile money** : la référence de transaction est obligatoire ;
   - **Gratuit** : choisissez le motif (programme social, indigent, personnel, campagne) ;
   - **À crédit** : une créance patient est créée ;
   - **Prise en charge** : indiquez l'organisme.
5. Appuyez sur **Encaisser et émettre le reçu**, puis imprimez le ticket ou partagez-le (WhatsApp).

**Autres tâches**

- **Régler une créance** : ouvrez *Patients*, puis la fiche du patient, puis *Régler la créance*.
- **Dépense** : ouvrez *Trésorerie* puis *Nouvelle dépense*. Indiquez le bénéficiaire, le motif, le compte et la photo du justificatif. Au-delà du seuil, la dépense attend la validation de la direction. Une sortie supérieure au solde est refusée.
- **Reverser la caisse mobile** à la caisse centrale : *Trésorerie*, puis *Mouvement interne*. Indiquez qui remet et qui reçoit ; la pièce est signée par les deux.
- **Arrêté de caisse** (chaque soir) : *Trésorerie*, puis *Arrêté de caisse*. Saisissez le nombre de billets et de pièces de chaque coupure. L'écart est calculé ; le motif est obligatoire s'il y en a un. Imprimez le PDF et signez-le.

**Annulation** : un caissier ne peut pas annuler. Signalez l'erreur au comptable, qui annule avec un motif.

## Agent de service (laboratoire, consultation, désintoxication, massages)

- Vous enregistrez **les actes de votre service uniquement**, sur le téléphone du service, même hors ligne.
- Le lendemain, vous recevez le **relevé journalier des actes**. Vérifiez chaque ligne, cochez « Confirmé » et notez les écarts. Le responsable signe.

**Agent de désintoxication :**

- **Inscrire un patient** : *Désintox*, puis *Inscrire*. Choisissez le patient, le programme, puis les responsables du paiement (nom, lien, téléphone).
- **Versement** : ouvrez la fiche du patient, puis *Nouveau versement*. Indiquez le montant, qui paie et le mode. Le reçu indique le montant versé ce jour, le total déjà versé et le reste à payer.
- **Sortie** : ouvrez la fiche, puis *Enregistrer la sortie* et choisissez le motif. Le *Rapport de sortie du patient* (PDF) s'imprime ou se partage.

La liste de travail a trois onglets : *En cours*, *Sortis avec solde dû* et *Archives*.

- Un patient soldé disparaît de la liste 30 jours après sa sortie.
- Un patient qui doit encore de l'argent reste dans l'onglet *Sortis avec solde dû* jusqu'au paiement complet.
- Rien n'est jamais effacé : les dossiers archivés restent consultables.

## Responsable de service

- Consulte les relevés de son service et les confirme : **signature et cachet** sur le relevé papier.
- Signale tout écart au comptable : acte non réalisé, acte réalisé mais non enregistré, montant différent.

## Comptable

**Le matin, sur le PC central :**

1. Vérifiez que tous les appareils sont synchronisés (écran *Synchronisation*).
2. Dans *Relevés journaliers*, cliquez sur **Générer tous les services** pour la veille. Imprimez les relevés et remettez-les aux services.
3. Au retour des relevés signés, marquez-les *retournés signés* en joignant la photo. Saisissez les écarts éventuels : chacun crée une **fiche d'écart**, à justifier ou à régulariser.
4. Dans *Comptabilité*, onglet *Clôtures*, **clôturez la veille** pour chaque entité. Plus aucune saisie n'est ensuite possible sur cette date.

**En continu :**

- **Annuler** une opération : par contre-opération, avec un motif obligatoire. Rien ne se supprime.
- Traiter les **anomalies de synchronisation** (*Comptabilité*, onglet *Anomalies*) : versements simultanés hors ligne, conflits sur un dossier patient, etc.
- **Rouvrir une journée** : faites la demande, avec motif, dans *Comptabilité › Clôtures*. La direction doit l'approuver.
- **Dons et subventions** : enregistrez chaque don et remettez le reçu au donateur. Les conventions de subvention se suivent ligne par ligne (budget, réalisé, solde).
- Valider le **plan comptable** dans *Paramétrage › Plan comptable*. Le centre de santé est en SYSCOHADA, l'ONG en SYCEBNL.

**Paramétrage (sur le PC central) :** tout s'ajoute, se modifie et se retire, sans toucher au code.

- **Structure et documents** : vous pouvez importer le logo, ou importer une entête toute faite (l'image de votre papier à en-tête, qui remplace alors l'entête générée). Vous pouvez aussi modifier les textes de l'entête et activer ou non le logo en filigrane (documents et écran).
- **Services, actes et prix** : ajouter un service ou un acte, changer un prix (il s'applique à partir d'aujourd'hui, le passé ne change pas), renommer, retirer.
- **Programmes de désintoxication**, **comptes de trésorerie** (banques, mobile money, caisses), **plan comptable**, **schémas d'écritures**, **seuils et délais**, **utilisateurs**.
- Retirer un élément qui n'a jamais servi le supprime. Retirer un élément qui a déjà servi le **désactive** : il disparaît des listes de saisie, mais l'historique et la comptabilité restent intacts. On peut le réactiver.

**Rapports et états (écran Rapports) :** choisissez l'état, la période (jour, semaine, mois, trimestre, année ou dates libres) et les filtres (entité, service, utilisateur, appareil, subvention), puis exportez en PDF ou Excel. Pour contrôler un service sur place, utilisez la « Liste des actes à contrôler sur place » : chaque acte a une case « Constaté ».

**Comptabilité :** saisie d'écritures et soldes d'ouverture (journal AN), rapprochement bancaire, lettrage, clôture d'exercice, export Sage. Le bilan, le compte de résultat, les notes annexes et les prévisions se trouvent dans Rapports, catégorie « États financiers ».

## Pharmacien

- **Vente** : Pharmacies et stocks, puis *Vente*. Les lots sont pris du premier périmé au dernier (FEFO).
- **Délivrances** : pendant une hospitalisation (depuis la fiche du séjour) ou en désintoxication (depuis la fiche du patient). Choisissez *compris dans le forfait* ou *facturé au patient*.
- **Entrées** : achat avec n° de lot et péremption, ou don en nature (reçu par l'ONG et transféré au centre).
- **Inventaire** : imprimez la fiche de comptage, saisissez les quantités comptées et validez. Les écarts sont comptabilisés.

## Direction, présidence, trésorerie

- **Tableau de bord** : recettes, charges, soldes de chaque caisse, banque et mobile money, santé de chaque activité (en hausse, stable ou en baisse), alertes.
- **Valider les dépenses** au-delà du seuil : *Trésorerie*, section *Dépenses en attente de validation*.
- **Approuver les réouvertures** de journée demandées par le comptable.
- **Rapports** : rapport financier du jour avec note de synthèse, brouillards, reçus émis et annulés, au format PDF.

## Administrateur

- Gère le **paramétrage** : structure, utilisateurs, appareils, tarifs, seuils, sauvegardes.
- **Ne saisit aucune opération** : le logiciel le lui interdit.
- Autorise les nouveaux appareils et **révoque** un appareil perdu.
- Fait la **sauvegarde quotidienne** sur le disque externe (voir le guide d'installation).

## Auditeur

- **Lecture seule complète**, y compris le **journal d'audit** (*Comptabilité*, onglet *Audit*).
- Le logiciel vérifie en continu l'intégrité de la chaîne d'audit. Toute altération du fichier, même faite en dehors du logiciel, est signalée.
