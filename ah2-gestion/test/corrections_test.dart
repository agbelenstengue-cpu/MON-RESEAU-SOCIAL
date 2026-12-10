/// Corrections demandées après le premier essai : laboratoire (client divers,
/// statuts), dépenses par nature, remèdes au litre, fiche de suivi, compte
/// rendu du soir, saisie à une date passée, audit, statistiques.
library;

import 'dart:convert';

import 'package:ah2_gestion/demo/demonstration.dart';
import 'package:ah2_gestion/modules/actes/actes.dart';
import 'package:ah2_gestion/modules/comptabilite/import_sage.dart';
import 'package:ah2_gestion/modules/comptabilite/moteur.dart';
import 'package:ah2_gestion/modules/depenses/accords.dart';
import 'package:ah2_gestion/modules/depenses/depenses.dart';
import 'package:ah2_gestion/modules/desintox/desintox.dart';
import 'package:ah2_gestion/modules/kiosques/kiosques.dart';
import 'package:ah2_gestion/modules/paie/paie.dart';
import 'package:ah2_gestion/modules/patients/patients.dart';
import 'package:ah2_gestion/modules/stocks/stocks.dart';
import 'package:ah2_gestion/modules/tresorerie/tresorerie.dart';
import 'package:ah2_gestion/modules/ventes/ventes.dart';
import 'package:ah2_gestion/noyau/operations.dart';
import 'package:ah2_gestion/noyau/outils.dart';
import 'package:ah2_gestion/noyau/session.dart';
import 'package:ah2_gestion/rapports/catalogue.dart';
import 'package:ah2_gestion/rapports/etats_gestion.dart';
import 'package:ah2_gestion/rapports/etats_stocks_hospitalisation.dart';
import 'package:ah2_gestion/rapports/etats_suivi_audit.dart';
import 'package:ah2_gestion/rapports/etats_ventes.dart';
import 'package:ah2_gestion/rapports/modele.dart';
import 'package:ah2_gestion/rapports/statistiques.dart';
import 'package:test/test.dart';

import 'aide.dart';

void main() {
  test('laboratoire : client divers nommé, statuts demandé, réalisé, remis', () {
    final env = Environnement(debut: DateTime(2026, 11, 2, 9));
    final c = env.sessionCentrale('comptable');
    final b = env.central;
    final op = Actes.enregistrer(c, activite: 'LAB', actes: const [DemandeActe('LAB-GS'), DemandeActe('LAB-TDR')], mode: Modes.especes,
        client: 'Mme Atangana', statut: 'demande');
    expect(b.valeur('SELECT client FROM actes WHERE uuid_op=? LIMIT 1', [op.uuid]), 'Mme Atangana');
    expect(b.valeur('SELECT statut FROM actes WHERE uuid_op=? LIMIT 1', [op.uuid]), 'demande');
    Actes.changerStatut(c, op.uuid, 'realise');
    Actes.changerStatut(c, op.uuid, 'remis');
    expect(b.valeur('SELECT statut FROM actes WHERE uuid_op=? LIMIT 1', [op.uuid]), 'remis');
    final anonyme = Actes.enregistrer(c, activite: 'LAB', actes: const [DemandeActe('LAB-VIH')], mode: Modes.especes);
    expect(anonyme.d('client'), 'Client divers');
  });

  test('dépense par nature : le compte est trouvé sans le choisir ; dépenses répétitives', () {
    final env = Environnement(debut: DateTime(2026, 11, 2, 9));
    final c = env.sessionCentrale('comptable');
    final b = env.central;
    b.transaction(() => b.exec(
        "INSERT INTO mouvements_tresorerie(uuid_op, tresorerie, date, horodatage, montant, libelle) VALUES ('init','CS-CAISSE','2026-11-01','2026-11-01T08:00:00',500000,'Fonds')"));
    final natures = Depenses.natures(b, 'CS');
    expect(natures.map((n) => n['code']), containsAll(['ELEC', 'EAU', 'CARB']));
    final compteElec = natures.firstWhere((n) => n['code'] == 'ELEC')['compte'] as String;
    final avant = Moteur.solde(b, 'CS', compteElec);
    Tresorerie.depense(c, entite: 'CS', beneficiaire: 'ENEO', nature: 'ELEC', montant: 20000, tresorerie: 'CS-CAISSE');
    expect(Moteur.solde(b, 'CS', compteElec) - avant, 20000);
    expect(b.valeur("SELECT nature FROM depenses WHERE beneficiaire='ENEO'"), 'ELEC');
    Depenses.enregistrerModele(c, entite: 'CS', nature: 'LOYER', beneficiaire: 'Bailleur', montant: 20000, jour: 5);
    var aPayer = Depenses.aPayerCeMois(b);
    expect(aPayer.single['payee'], false);
    Tresorerie.depense(c, entite: 'CS', beneficiaire: 'Bailleur', nature: 'LOYER', montant: 20000, tresorerie: 'CS-CAISSE');
    aPayer = Depenses.aPayerCeMois(b);
    expect(aPayer.single['payee'], true);
    expect(Moteur.ecrituresDesequilibrees(b), isEmpty);
  });

  test('remèdes au litre : prix réservé au comptable, distribution du jour, fiche de suivi', () {
    final env = Environnement(debut: DateTime(2026, 11, 2, 9));
    final c = env.sessionCentrale('comptable');
    final b = env.central;
    expect(() => Stocks.prixLitre(Session.pour(b, 'caisse'), 'AE', 1500), throwsA(isA<DroitRefuse>()));
    Stocks.prixLitre(c, 'AE', 1500);
    final fournisseur = Stocks.creerFournisseur(c, nom: 'Tradipraticien').d<String>('id');
    // Un bidon de 25 litres (la taille varie).
    Stocks.entrer(c, stock: 'PHT', origine: 'achat', fournisseur: fournisseur, lignes: const [LigneStock('AE', 25)]);
    expect(Stocks.quantite(b, 'AE'), 25);
    final dossiers = [
      for (final n in ['UN', 'DEUX', 'TROIS'])
        Desintox.inscrire(c, patient: Patients.creer(c, nom: n).d<String>('id'), programme: 'RES-30', responsables: const [Responsable('A', 'b', '1')])
            .d<String>('id')
    ];
    // Un geste : 1 litre par patient présent.
    Stocks.servirRemede(c, produit: 'AE', parDossier: {for (final d in dossiers) d: 1});
    env.horloge.avancer(jours: 1);
    Stocks.servirRemede(c, produit: 'AE', parDossier: {for (final d in dossiers) d: 1});
    expect(Stocks.quantite(b, 'AE'), 19);
    // Le prix change : le passé ne bouge pas (coût du litre reçu).
    Stocks.prixLitre(c, 'AE', 2000);
    expect(b.valeur('SELECT medicaments_compris FROM desintox_dossiers WHERE id=?', [dossiers.first]), 3000);
    final fiche = EtatsSuivi.desintox(b, dossiers.first);
    expect(fiche.sections.first.lignes.length, 2);
    expect(fiche.sections.first.ligneTotal![4], 3000);
    expect(fiche.synthese.any((s) => s.$1.startsWith('Coût des produits compris') && s.$2 == fcfa(3000)), isTrue);
    expect(Moteur.ecrituresDesequilibrees(b), isEmpty);
    // Le changement de prix figure dans l'état des modifications.
    final modifs = EtatsAudit.modifications(b, const Periode('2026-11-01', '2026-11-30'));
    expect(modifs.sections.first.lignes.where((l) => '${l[1]}'.contains('prix_litre:AE')).length, 2);
  });

  test('compte rendu du soir avec observations du comptable', () {
    final env = Environnement(debut: DateTime(2026, 11, 2, 9));
    final c = env.sessionCentrale('comptable');
    final b = env.central;
    Actes.enregistrer(c, activite: 'LAB', actes: const [DemandeActe('LAB-GS')], mode: Modes.especes, client: 'Client divers');
    Depenses.observer(c, date: '2026-11-02', observations: 'Coupure de courant de 2 heures.');
    final cr = EtatsSuivi.compteRendu(b, '2026-11-02');
    expect(cr.sections.first.lignes, isNotEmpty);
    expect(cr.sections.last.lignes.single.single, 'Coupure de courant de 2 heures.');
    // Modifiable le soir même.
    Depenses.observer(c, date: '2026-11-02', observations: 'RAS.');
    expect(Depenses.observations(b, '2026-11-02'), 'RAS.');
  });

  test('saisie à une date passée : réservée, double date, jamais dans le futur', () {
    final env = Environnement(debut: DateTime(2026, 11, 2, 9));
    final b = env.central;
    final c = env.sessionCentrale('comptable');
    b.dateSaisie = '2026-02-10';
    final op = Actes.enregistrer(c, activite: 'LAB', actes: const [DemandeActe('LAB-GS')], mode: Modes.especes);
    expect(op.dateOp, '2026-02-10');
    expect(op.donnees['_saisi_le'], startsWith('2026-11-02'));
    expect(() => Actes.enregistrer(Session.pour(b, 'caisse'), activite: 'LAB', actes: const [DemandeActe('LAB-GS')], mode: Modes.especes),
        throwsA(isA<DroitRefuse>()));
    b.dateSaisie = '2026-12-01';
    expect(() => Actes.enregistrer(c, activite: 'LAB', actes: const [DemandeActe('LAB-GS')], mode: Modes.especes), throwsA(anything));
    b.dateSaisie = null;
    final r = EtatsAudit.saisiesRetroactives(b, const Periode('2026-01-01', '2026-12-31'));
    expect(r.sections.first.lignes.length, 1);
  });

  test('statistiques et tous les états du catalogue sur la démonstration', () {
    final env = Environnement(debut: DateTime(2026, 11, 2, 9));
    final b = env.central;
    Demo.donneesFictives(b);
    final st = Statistiques.calculer(b, const Periode('2026-10-01', '2026-11-02'));
    expect(st.recettes.points.length, 33);
    expect(st.recettes.total, greaterThan(0));
    final annuel = Statistiques.calculer(b, const Periode('2026-01-01', '2026-12-31'));
    expect(annuel.parMois, isTrue);
    expect(annuel.recettes.points.length, 12);
    expect(annuel.recettes.total, st.recettes.total);
    // Chaque état du catalogue se produit sans erreur.
    final p = Parametres(const Filtres(Periode('2026-10-01', '2026-11-02')), date: '2026-11-02');
    for (final d in Catalogue.tous) {
      if (d.filtres.contains(Filtre.patient) || d.filtres.contains(Filtre.employe)) continue;
      expect(() => d.produire(b, p), returnsNormally, reason: d.id);
    }
  });

  test('version définitive : salariés H2H, dette et sanction, paiement par employé, transfert centre-ONG, régularisation', () {
    final env = Environnement(debut: DateTime(2026, 11, 28, 9));
    final c = env.sessionCentrale('comptable');
    final b = env.central;
    b.transaction(() => b.definirParam('demonstration', '0'));
    expect(Paie.importerSalariesInitiaux(c), 30);
    expect(Paie.importerSalariesInitiaux(c), 0, reason: 'une seule fois');
    expect(Paie.prochainMatricule(b), 'H2H033');
    final cs = Paie.employes(b, 'CS', actifs: true);
    expect(cs.first['nom'], 'Rev. Peter NILLONG', reason: 'le responsable en tête');
    expect(Paie.employes(b, 'ONG').first['nom'], 'NJAPCHA Clément');
    expect(cs.length, 24);
    final bango = b.valeur("SELECT id FROM employes WHERE matricule='H2H009'") as String;
    expect(Paie.detteEnCours(b, bango), 74350);
    // Un employé passe à l'ONG, son matricule et son entité restent modifiables.
    final ogidi = b.ligne("SELECT * FROM employes WHERE matricule='H2H008'")!;
    Paie.enregistrerEmploye(c, id: ogidi['id'] as String, nom: 'OGIDI Martin', entite: 'ONG', salaireBase: 50000, matricule: 'H2H008');
    expect(b.valeur("SELECT entite FROM employes WHERE matricule='H2H008'"), 'ONG');
    // Paie de novembre : sanction et retenue sur dette.
    final tchouka = b.valeur("SELECT id FROM employes WHERE matricule='H2H004'") as String;
    final op = Paie.calculer(c, entite: 'CS', periode: '2026-11', sanctions: {tchouka: 5000});
    final bu = {for (final x in op.d<List>('bulletins').cast<Map>()) x['employe']: x};
    expect(bu[bango]!['net'], 40000);
    expect(bu[tchouka]!['net'], 65000);
    expect(Paie.detteEnCours(b, bango), 64350);
    // Paiement d'un seul employé, en espèces, caisse vide : accepté.
    Paie.payer(c, entite: 'CS', periode: '2026-11', mode: Modes.especes, employes: [bango]);
    expect(Paie.netAPayer(b, 'CS', bango), 0);
    expect(Paie.netAPayer(b, 'CS', tchouka), 65000);
    expect(() => Paie.annulerPaie(c, entite: 'CS', periode: '2026-11'), throwsA(isA<RegleMetier>()));
    // Transfert du centre vers l'ONG pour payer les salaires de l'ONG.
    Tresorerie.transfertEntites(c, source: 'CS-CAISSE', destination: 'ONG-CAISSE', montant: 200000, motif: 'Salaires ONG');
    expect(Tresorerie.solde(b, 'ONG-CAISSE'), 200000);
    expect(Tresorerie.soldeLiaison(b), 200000);
    expect(-Moteur.solde(b, 'ONG', '4671'), 200000);
    // Régularisation au comptage réel.
    Tresorerie.regulariser(c, tresorerie: 'CS-CAISSE', reel: 35000, motif: 'Comptage du 28/11');
    expect(Tresorerie.solde(b, 'CS-CAISSE'), 35000);
    expect(b.param('controle_caisse_depuis'), '2026-11-28');
    expect(Moteur.ecrituresDesequilibrees(b), isEmpty);
  });

  test('vente de miel et de massage en un geste ; fiche de stock ; relevé des ventes', () {
    final env = Environnement(debut: DateTime(2026, 11, 28, 9));
    final c = env.sessionCentrale('comptable');
    final b = env.central;
    Stocks.enregistrerProduit(c, code: 'MIEL', designation: 'Miel (bouteille d’un litre)', stock: 'PHT', unite: 'bouteille', prixVente: 5000);
    Stocks.entrer(c, stock: 'PHT', origine: 'production', lignes: const [LigneStock('MIEL', 20, coutUnitaire: 2500)]);
    Stocks.entrer(c, stock: 'PHT', origine: 'achat', lignes: const [LigneStock('MIEL', 5, coutUnitaire: 3000)]);
    expect(Stocks.quantite(b, 'MIEL'), 25);
    final ops = Ventes.vendre(c,
        articles: const [ArticleVente('MIEL', quantite: 3), ArticleVente('MASS-30', service: true)], mode: Modes.especes, client: 'M. Abena');
    expect(ops.length, 2);
    expect(Stocks.quantite(b, 'MIEL'), 22);
    expect(Tresorerie.solde(b, 'CS-CAISSE'), 3 * 5000 + 5000);
    final r = EtatsVentes.releve(b, const Periode('2026-11-28', '2026-11-28'));
    expect(r.sections.first.lignes.length, 2);
    expect(r.synthese.last.$2, fcfa(20000));
    expect(r.sections.first.lignes.first[2], 'M. Abena');
    final f = EtatsVentes.ficheStock(b, 'PHT', const Periode('2026-11-01', '2026-11-30'), produit: 'MIEL');
    final lignes = f.sections.single.lignes;
    expect(lignes.last[5], 22);
    expect(f.sections.single.ligneTotal![3], 25);
    expect(f.sections.single.ligneTotal![4], 3);
    expect(() => Ventes.vendre(c, articles: const [ArticleVente('MIEL', quantite: 100)]), throwsA(isA<RegleMetier>()));
    expect(Moteur.ecrituresDesequilibrees(b), isEmpty);
  });

  test('import depuis Sage : titres reconnus, comptes créés, écritures à leur date', () {
    final env = Environnement(debut: DateTime(2026, 11, 28, 9));
    final c = env.sessionCentrale('comptable');
    final b = env.central;
    const csv = 'Code journal;Date;N° pièce;N° compte général;Libellé;Débit;Crédit\n'
        'CA1;15/03/2026;P001;605100;Électricité mars;12 500,00;\n'
        'CA1;15/03/2026;P001;571100;Électricité mars;;12 500,00\n'
        'BQ1;20/03/2026;P002;521100;Subvention;300000;\n'
        'BQ1;20/03/2026;P002;758800;Subvention;;290000\n';
    final l = ImportSage.lire(utf8.encode(csv));
    expect(l.lignes.length, 4);
    expect(l.desequilibrees().length, 1);
    final (n, refus) = ImportSage.importer(c, entite: 'CS', lecture: l);
    expect(n, 1);
    expect(refus.single, contains('déséquilibrée'));
    expect(b.valeur("SELECT date FROM ecritures WHERE libelle LIKE 'Import Sage%P001%'"), '2026-03-15');
    expect(b.valeur("SELECT 1 FROM comptes WHERE entite='CS' AND numero='605100'"), 1);
    expect(Moteur.ecrituresDesequilibrees(b), isEmpty);
  });

  test('annuler une avance saisie par erreur', () {
    final env = Environnement(debut: DateTime(2026, 11, 28, 9));
    final c = env.sessionCentrale('comptable');
    final b = env.central;
    final e = Paie.enregistrerEmploye(c, nom: 'TEST Avance', entite: 'CS', salaireBase: 50000).d<String>('id');
    final av = Paie.avance(c, employe: e, montant: 20000);
    expect(Paie.avancesEnCours(b, e), 20000);
    Operations.annuler(c, av.uuid, 'Saisie par erreur');
    expect(Paie.avancesEnCours(b, e), 0);
    expect(Tresorerie.solde(b, 'CS-CAISSE'), 0);
    // Une avance déjà déduite d'une paie : il faut d'abord refaire la paie.
    final av2 = Paie.avance(c, employe: e, montant: 10000);
    Paie.calculer(c, entite: 'CS', periode: '2026-11');
    expect(() => Operations.annuler(c, av2.uuid, 'Erreur'), throwsA(isA<RegleMetier>()));
    Paie.annulerPaie(c, entite: 'CS', periode: '2026-11');
    Operations.annuler(c, av2.uuid, 'Erreur');
    expect(Paie.avancesEnCours(b, e), 0);
    expect(Moteur.ecrituresDesequilibrees(b), isEmpty);
  });

  test('cahier des OK : noté avec l’heure, dans le compte rendu du soir', () {
    final env = Environnement(debut: DateTime(2026, 11, 30, 10, 15));
    final c = env.sessionCentrale('comptable');
    final b = env.central;
    expect(() => Accords.noter(c, beneficiaire: 'X', categorie: 'externe', nature: 'gratuit', motif: ''), throwsA(isA<RegleMetier>()));
    Accords.noter(c, beneficiaire: 'Mme Ngo', categorie: 'externe', nature: 'moitie', montant: 2500, services: 'Laboratoire', motif: 'Urgence');
    final p = Patients.creer(c, nom: 'INTERNE').d<String>('id');
    Accords.noter(c, patient: p, categorie: 'interne', nature: 'sans_paiement', motif: 'Famille paiera vendredi');
    expect(Accords.duJour(b, '2026-11-30').length, 2);
    expect(Accords.duJour(b, '2026-11-30').last['horodatage'], startsWith('2026-11-30T10:15'));
    final cr = EtatsSuivi.compteRendu(b, '2026-11-30');
    expect(cr.sections.firstWhere((x) => x.titre == 'OK accordés par le responsable').lignes.length, 2);
    expect(EtatsAudit.accords(b, const Periode('2026-11-01', '2026-11-30')).sections.first.lignes.length, 2);
  });

  test('kiosques : argent remis, achats au marché, versements, résultat ; corrections du patient et de la date d’entrée', () {
    final env = Environnement(debut: DateTime(2026, 11, 30, 10));
    final c = env.sessionCentrale('comptable');
    final b = env.central;
    expect(Kiosques.liste(b).length, 3);
    Kiosques.renommer(c, 'KIOSQ1', 'Kiosque de l’entrée');
    Kiosques.remettre(c, kiosque: 'KIOSQ1', montant: 50000, remisPar: 'Comptable', recuPar: 'Mme Ada');
    Kiosques.acheter(c, kiosque: 'KIOSQ1', montant: 32000, motif: 'Vivres et boisson');
    Kiosques.verser(c, kiosque: 'KIOSQ1', montant: 45000, periode: 'Ventes du jour', versePar: 'Mme Ada');
    final x = Kiosques.situation(b, 'KIOSQ1', '2026-11-01', '2026-11-30');
    expect(x['remis'], 50000);
    expect(x['achats'], 32000);
    expect(x['verse'], 45000);
    expect(x['resultat'], 13000);
    expect(x['en_main'], 18000);
    expect(Tresorerie.solde(b, 'CS-CAISSE'), -50000 + 45000);
    expect(EtatsVentes.kiosques(b, const Periode('2026-11-01', '2026-11-30')).sections.length, 4);
    // Corrections : nom du patient, date d'entrée en désintoxication.
    final p = Patients.creer(c, nom: 'NGOO').d<String>('id');
    Patients.modifier(c, p, {'nom': 'NGO'});
    expect(b.valeur('SELECT nom FROM patients WHERE id=?', [p]), 'NGO');
    final d = Desintox.inscrire(c, patient: p, programme: 'RES-30', responsables: const [Responsable('A', 'b', '1')]).d<String>('id');
    Desintox.corrigerDateEntree(c, d, '2026-11-20', 'Erreur de saisie');
    expect(b.valeur('SELECT date_entree FROM desintox_dossiers WHERE id=?', [d]), '2026-11-20');
    final liste = EtatsGestion.desintoxListeGenerale(b, const Periode('2026-11-01', '2026-11-30'));
    expect(liste.sections.first.lignes.single[2], 'NGO');
    expect(liste.sections.first.lignes.single[7], 10);
    expect(Moteur.ecrituresDesequilibrees(b), isEmpty);
  });

  test('pharmacie : liste d’inventaire, quantités comptées, vente en gros et au détail, état du stock', () {
    final env = Environnement(debut: DateTime(2026, 12, 1, 9));
    final c = env.sessionCentrale('comptable');
    final b = env.central;
    expect(Stocks.importerListePharmacie(c), 100);
    expect(Stocks.importerListePharmacie(c), 0);
    final amox = b.ligne("SELECT * FROM produits WHERE designation='Amoxicilline' AND dosage='500 mg'")!;
    final code = amox['code'] as String;
    expect(amox['contenance'], 10);
    expect(amox['unite'], 'plaquette');
    // Prix : boîte achetée 3 000, vendue 4 000 en gros, 500 la plaquette.
    Stocks.enregistrerProduit(c,
        code: code, designation: 'Amoxicilline', stock: 'PHM', dosage: '500 mg', unite: 'plaquette', prixVente: 500, prixGros: 4000, prixAchatGros: 3000);
    // Inventaire : 2 boîtes + 3 plaquettes, puis correction à 2 boîtes.
    Stocks.fixerQuantite(c, produit: code, quantite: 23);
    expect(Stocks.quantite(b, code), 23);
    expect(Stocks.cump(b, code), 300);
    Stocks.fixerQuantite(c, produit: code, quantite: 20);
    expect(Stocks.quantite(b, code), 20);
    expect(Stocks.enBoites(b.ligne('SELECT * FROM produits WHERE code=?', [code])!, 13), '1 boîte + 3 plaquettes');
    // Vente : 1 boîte en gros et 3 plaquettes au détail.
    final ops = Ventes.vendre(c, articles: [ArticleVente(code, quantite: 1, gros: true), ArticleVente(code, quantite: 3)]);
    expect(ops.single.d<int>('total'), 4000 + 1500);
    expect(Stocks.quantite(b, code), 7);
    expect(Tresorerie.solde(b, 'CS-CAISSE'), 5500);
    final etat = EtatsStocks.etat(b, 'PHM', '2026-12-01');
    final ligne = etat.sections.expand((x) => x.lignes).firstWhere((l) => l[0] == 'Amoxicilline 500 mg');
    expect(ligne[1], '7 plaquettes');
    expect(ligne[4], 7 * 300);
    expect(Moteur.ecrituresDesequilibrees(b), isEmpty);
  });

  test('service de glace : crème confiée, versements partiels, reste à verser ; suppression d’un OK', () {
    final env = Environnement(debut: DateTime(2026, 12, 10, 9));
    final c = env.sessionCentrale('comptable');
    final b = env.central;
    expect(Kiosques.liste(b).any((k) => k['code'] == 'KIOSQG'), isTrue);
    Kiosques.confier(c, kiosque: 'KIOSQG', designation: 'Crème glacée', quantite: 1, prixUnitaire: 12000);
    Kiosques.verser(c, kiosque: 'KIOSQG', montant: 6000, periode: 'Ventes du jour');
    expect(Kiosques.aVerser(b, 'KIOSQG')['reste'], 6000);
    env.horloge.avancer(jours: 1);
    Kiosques.verser(c, kiosque: 'KIOSQG', montant: 6000, periode: 'Complément');
    expect(Kiosques.aVerser(b, 'KIOSQG')['reste'], 0);
    expect(Tresorerie.solde(b, 'CS-CAISSE'), 12000);
    final ok = Accords.noter(c, beneficiaire: 'X', categorie: 'externe', nature: 'gratuit', motif: 'Erreur');
    Operations.annuler(c, ok.uuid, 'Saisi par erreur');
    expect(Accords.duJour(b, '2026-12-11'), isEmpty);
  });

  test('vente de miel avec un OK : le miel sort du stock au prix accordé, l’OK est noté', () {
    final env = Environnement(debut: DateTime(2026, 12, 10, 9));
    final c = env.sessionCentrale('comptable');
    final b = env.central;
    Stocks.enregistrerProduit(c, code: 'MIEL', designation: 'Miel (bouteille d’un litre)', stock: 'PHT', unite: 'bouteille', prixVente: 5000);
    Stocks.entrer(c, stock: 'PHT', origine: 'initial', lignes: const [LigneStock('MIEL', 10, coutUnitaire: 2500)]);
    // À moitié prix.
    Ventes.vendre(c, articles: const [ArticleVente('MIEL', quantite: 2)], okNature: 'moitie', okMotif: 'Pasteur de passage', client: 'M. Eto');
    expect(Stocks.quantite(b, 'MIEL'), 8);
    expect(Tresorerie.solde(b, 'CS-CAISSE'), 5000);
    // Montant convenu avec un massage.
    Ventes.vendre(c, articles: const [ArticleVente('MIEL', quantite: 1), ArticleVente('MASS-30', service: true)], okNature: 'montant', okMontant: 6000, okMotif: 'Famille');
    expect(Stocks.quantite(b, 'MIEL'), 7);
    expect(Tresorerie.solde(b, 'CS-CAISSE'), 11000);
    // Gratuit : sort du stock, aucun encaissement.
    Ventes.vendre(c, articles: const [ArticleVente('MIEL', quantite: 1)], okNature: 'gratuit', okMotif: 'Indigent');
    expect(Stocks.quantite(b, 'MIEL'), 6);
    expect(Tresorerie.solde(b, 'CS-CAISSE'), 11000);
    // Sans paiement préalable : à crédit sur le patient.
    expect(() => Ventes.vendre(c, articles: const [ArticleVente('MIEL')], okNature: 'sans_paiement', okMotif: 'Paiera demain'), throwsA(isA<RegleMetier>()));
    final p = Patients.creer(c, nom: 'DOIT').d<String>('id');
    Ventes.vendre(c, articles: const [ArticleVente('MIEL')], okNature: 'sans_paiement', okMotif: 'Paiera demain', patient: p);
    expect(Stocks.quantite(b, 'MIEL'), 5);
    expect(Actes.creance(b, p), 5000);
    expect(Accords.duJour(b, '2026-12-10').length, 4);
    expect(Moteur.ecrituresDesequilibrees(b), isEmpty);
  });

  test('examen remis à la date de sa demande ; relevé des encaissements et décaissements du jour', () {
    final env = Environnement(debut: DateTime(2026, 12, 10, 9));
    final c = env.sessionCentrale('comptable');
    final b = env.central;
    final op = Actes.enregistrer(c, activite: 'LAB', actes: const [DemandeActe('LAB-GS')], mode: Modes.especes, client: 'Mme A', statut: 'demande');
    Tresorerie.depense(c, entite: 'CS', beneficiaire: 'ENEO', nature: 'ELEC', montant: 500, tresorerie: 'CS-CAISSE');
    final refait = Actes.redater(c, op.uuid, '2026-12-08');
    expect(refait.dateOp, '2026-12-08');
    expect(b.valeur('SELECT statut FROM actes WHERE uuid_op=?', [refait.uuid]), 'demande');
    expect(b.valeur('SELECT client FROM actes WHERE uuid_op=?', [refait.uuid]), 'Mme A');
    expect(EtatsVentes.releve(b, const Periode('2026-12-10', '2026-12-10')).sections.first.lignes, isEmpty);
    expect(EtatsVentes.releve(b, const Periode('2026-12-08', '2026-12-08')).sections.first.lignes.length, 1);
    final r = EtatsVentes.encaissementsDecaissements(b, '2026-12-08');
    expect(r.sections.first.lignes.single[2], contains('Groupe sanguin'));
    expect(r.zoom, greaterThan(1));
    expect(EtatsVentes.encaissementsDecaissements(b, '2026-12-10').sections[1].lignes.length, 2, reason: 'dépense et annulation de l’ancien examen');
    expect(Moteur.ecrituresDesequilibrees(b), isEmpty);
  });
}
