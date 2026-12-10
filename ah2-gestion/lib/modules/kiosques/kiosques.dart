/// Kiosques de restauration : argent remis depuis la caisse principale,
/// achats au marché (vivres, boissons), versements des ventes (chaque jour ou
/// chaque semaine), argent restant au kiosque et résultat.
library;

import '../../noyau/base.dart';
import '../../noyau/operations.dart';
import '../../noyau/outils.dart';
import '../../noyau/session.dart';
import '../comptabilite/moteur.dart';
import '../parametrage/parametrage.dart';
import '../tresorerie/tresorerie.dart';

class Kiosques {
  /// Kiosques actifs : [code, libellé, caisse du kiosque].
  static List<Ligne> liste(Base b) => b.lignes(
      "SELECT a.code, a.libelle, t.id AS caisse FROM activites a JOIN tresoreries t ON t.id='CS-'||a.code "
      "WHERE a.code LIKE 'KIOSQ%' AND a.actif=1 ORDER BY a.code");

  static Ligne _kiosque(Base b, String code) =>
      liste(b).where((k) => k['code'] == code).firstOrNull ?? (throw const RegleMetier('Kiosque introuvable.'));

  static void creer(Session s, String nom) => Parametrage.modifier(s, 'parametrage', 'kiosque:$nom', () {
        final b = s.base;
        if (nom.trim().isEmpty) throw const RegleMetier('Le nom du kiosque est obligatoire.');
        var n = 1;
        while (b.valeur('SELECT 1 FROM activites WHERE code=?', ['KIOSQ$n']) != null) {
          n++;
        }
        b.exec("INSERT INTO activites(code, libelle, entite, service, type_releve) VALUES (?,?,'CS',0,'actes')", ['KIOSQ$n', nom.trim()]);
        b.exec("INSERT INTO tresoreries(id, entite, type, libelle, compte, journal, centrale) VALUES (?,'CS','caisse',?,'5712','CA1',0)",
            ['CS-KIOSQ$n', 'Caisse ${nom.trim()}']);
      }, nouveau: nom);

  static void renommer(Session s, String code, String nom) => Parametrage.modifier(s, 'parametrage', 'kiosque:$code', () {
        if (nom.trim().isEmpty) throw const RegleMetier('Le nom est obligatoire.');
        s.base.exec('UPDATE activites SET libelle=? WHERE code=?', [nom.trim(), code]);
        s.base.exec('UPDATE tresoreries SET libelle=? WHERE id=?', ['Caisse ${nom.trim()}', 'CS-$code']);
      }, nouveau: nom);

  /// Argent remis au kiosque (pour le marché) depuis la caisse principale.
  static Operation remettre(Session s, {required String kiosque, required int montant, String? source, required String remisPar, required String recuPar}) {
    final k = _kiosque(s.base, kiosque);
    return Tresorerie.virement(s,
        source: source ?? Tresorerie.caisseDe(s.base, 'CS'), destination: k['caisse'] as String, montant: montant, remisPar: remisPar, recuPar: recuPar);
  }

  /// Achat au marché (vivres, boissons, gaz…), payé avec l'argent du kiosque
  /// ou directement par la caisse principale.
  static Operation acheter(Session s,
      {required String kiosque, required int montant, required String motif, String beneficiaire = 'Marché', bool parCaissePrincipale = false}) {
    final b = s.base;
    final k = _kiosque(b, kiosque);
    return Tresorerie.depense(s,
        entite: 'CS',
        beneficiaire: beneficiaire.trim().isEmpty ? 'Marché' : beneficiaire,
        motif: motif.trim().isEmpty ? 'Ravitaillement ${k['libelle']}' : '${k['libelle']} : ${motif.trim()}',
        compteCharge: '6013',
        activite: kiosque,
        montant: montant,
        tresorerie: parCaissePrincipale ? Tresorerie.caisseDe(b, 'CS') : k['caisse'] as String);
  }

  /// Versement des ventes du kiosque à la caisse principale (journalier ou hebdomadaire).
  static Operation verser(Session s, {required String kiosque, required int montant, String? destination, String periode = '', String versePar = ''}) {
    final b = s.base;
    final k = _kiosque(b, kiosque);
    if (montant <= 0) throw const RegleMetier('Le montant doit être positif.');
    final dest = destination ?? Tresorerie.caisseDe(b, 'CS');
    return Operations.enregistrer(s, type: 'kiosque_versement', entite: 'CS', typePiece: 'REC', donnees: {
      'kiosque': kiosque,
      'libelle': k['libelle'],
      'montant': montant,
      'total': montant,
      'tresorerie': dest,
      'periode': periode.trim(),
      'payeur': versePar.trim(),
    });
  }

  /// Marchandise confiée à vendre (ex. 1 kg de crème glacée à 12 000 FCFA le
  /// kg) : la vendeuse doit en verser le prix, en une ou plusieurs fois.
  static Operation confier(Session s, {required String kiosque, required String designation, required double quantite, String unite = 'kg', required int prixUnitaire}) {
    final k = _kiosque(s.base, kiosque);
    if (quantite <= 0 || prixUnitaire <= 0) throw const RegleMetier('Quantité et prix doivent être positifs.');
    if (designation.trim().isEmpty) throw const RegleMetier('Indiquez ce qui est confié.');
    return Operations.enregistrer(s, type: 'kiosque_remise', entite: 'CS', donnees: {
      'kiosque': kiosque,
      'libelle': k['libelle'],
      'designation': designation.trim(),
      'quantite': quantite,
      'unite': unite.trim().isEmpty ? 'kg' : unite.trim(),
      'prix': prixUnitaire,
      'attendu': (quantite * prixUnitaire).round(),
    });
  }

  /// Montant attendu de tout ce qui a été confié, versé, et reste à verser (depuis le début).
  static Map<String, int> aVerser(Base b, String kiosque, {String? jusquau}) {
    final au = jusquau ?? dateIso(b.maintenant);
    final attendu = b.entier(
        "SELECT COALESCE(SUM(json_extract(donnees,'\$.attendu')),0) FROM operations WHERE type='kiosque_remise' "
        "AND json_extract(donnees,'\$.kiosque')=? AND date_op<=? AND uuid NOT IN (SELECT uuid_annule FROM annulations)",
        [kiosque, au]);
    final verse = b.entier(
        "SELECT COALESCE(SUM(json_extract(donnees,'\$.montant')),0) FROM operations WHERE type='kiosque_versement' "
        "AND json_extract(donnees,'\$.kiosque')=? AND date_op<=? AND uuid NOT IN (SELECT uuid_annule FROM annulations)",
        [kiosque, au]);
    return {'attendu': attendu, 'verse': verse, 'reste': attendu - verse};
  }

  /// Situation d'un kiosque sur une période.
  static Map<String, int> situation(Base b, String kiosque, String du, String au) {
    final caisse = 'CS-$kiosque';
    final remis = b.entier(
        "SELECT COALESCE(SUM(montant),0) FROM mouvements_tresorerie m WHERE tresorerie=? AND date BETWEEN ? AND ? AND montant>0 AND libelle LIKE 'Virement%'",
        [caisse, du, au]);
    final achats = b.entier("SELECT COALESCE(SUM(montant),0) FROM depenses WHERE activite=? AND date BETWEEN ? AND ? AND annule=0 AND statut='payee'",
        [kiosque, du, au]);
    final verse = b.entier(
        "SELECT COALESCE(SUM(json_extract(donnees,'\$.montant')),0) FROM operations WHERE type='kiosque_versement' "
        "AND json_extract(donnees,'\$.kiosque')=? AND date_op BETWEEN ? AND ? AND uuid NOT IN (SELECT uuid_annule FROM annulations)",
        [kiosque, du, au]);
    return {
      'remis': remis,
      'achats': achats,
      'verse': verse,
      'resultat': verse - achats,
      'en_main': Tresorerie.solde(b, caisse, jusquau: au),
    };
  }

  static void declarer() {
    Operations.declarer(_Versement());
    Operations.declarer(_Remise());
  }
}

class _Versement extends TypeOperation {
  @override
  String get type => 'kiosque_versement';
  @override
  String get module => 'caisse';
  @override
  String get libelle => 'Versement du kiosque';
  @override
  void appliquer(Base base, Operation op) {
    final t = op.d<String>('tresorerie');
    final m = op.d<int>('montant');
    final lib = 'Versement ${op.d('libelle')}${(op.d<String?>('periode') ?? '').isEmpty ? '' : ' (${op.d('periode')})'}';
    Moteur.generer(base, op, 'kiosque_versement', total: m, variables: Tresorerie.variables(base, t), activite: op.d('kiosque'), libelle: lib);
    Tresorerie.mouvement(base, op, t, m, lib);
  }
}

class _Remise extends TypeOperation {
  @override
  String get type => 'kiosque_remise';
  @override
  String get module => 'caisse';
  @override
  String get libelle => 'Marchandise confiée à vendre';
  @override
  bool get horsJournee => true;
  @override
  void appliquer(Base base, Operation op) {}
}
