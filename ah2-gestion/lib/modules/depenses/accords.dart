/// Cahier des « OK » accordés par le responsable : un examen ou un soin fait
/// sans paiement préalable, payé à moitié, ou pour un montant convenu pour
/// l'ensemble des services ; noté avec le patient, le motif et l'heure.
library;

import '../../noyau/base.dart';
import '../../noyau/operations.dart';
import '../../noyau/outils.dart';
import '../../noyau/session.dart';

class Accords {
  static const natures = {
    'sans_paiement': 'Sans paiement préalable (à régler plus tard)',
    'moitie': 'Moitié payée',
    'montant': 'Montant convenu pour l’ensemble',
    'gratuit': 'Gratuité',
  };

  static Operation noter(Session s,
      {String? patient,
      String beneficiaire = '',
      required String categorie,
      required String nature,
      int montant = 0,
      String services = 'Tous les services',
      required String motif}) {
    final b = s.base;
    if (!natures.containsKey(nature)) throw const RegleMetier('Nature de l’accord inconnue.');
    if (!['interne', 'externe'].contains(categorie)) throw const RegleMetier('Patient interne ou externe.');
    if (motif.trim().length < 3) throw const RegleMetier('Le motif est obligatoire.');
    if (montant < 0) throw const RegleMetier('Montant invalide.');
    if (nature == 'montant' && montant == 0) throw const RegleMetier('Indiquez le montant convenu.');
    var nom = beneficiaire.trim();
    if (patient != null) {
      final p = b.ligne('SELECT nom, prenoms FROM patients WHERE id=?', [patient]) ?? (throw const RegleMetier('Patient introuvable.'));
      nom = '${p['nom']} ${p['prenoms']}'.trim();
    }
    if (nom.isEmpty) throw const RegleMetier('Indiquez le nom du patient.');
    return Operations.enregistrer(s, type: 'accord', entite: 'CS', donnees: {
      'patient': patient,
      'beneficiaire': nom,
      'categorie': categorie,
      'nature': nature,
      'montant': montant,
      'services': services.trim().isEmpty ? 'Tous les services' : services.trim(),
      'motif': motif.trim(),
    });
  }

  static List<Ligne> duJour(Base b, String date) =>
      b.lignes('SELECT * FROM accords WHERE date=? AND annule=0 ORDER BY horodatage DESC', [date]);

  static void declarer() => Operations.declarer(_Accord());
}

class _Accord extends TypeOperation {
  @override
  String get type => 'accord';
  @override
  String get module => 'actes';
  @override
  String get libelle => 'OK accordé';
  @override
  void appliquer(Base base, Operation op) {
    final nom = base.valeur('SELECT nom FROM utilisateurs WHERE id=?', [op.utilisateur]) ?? op.utilisateur;
    base.exec(
        'INSERT INTO accords(uuid_op, date, horodatage, patient, beneficiaire, categorie, nature, montant, services, motif, accorde_par) '
        'VALUES (?,?,?,?,?,?,?,?,?,?,?)',
        [op.uuid, op.dateOp, op.horodatage, op.d('patient'), op.d('beneficiaire'), op.d('categorie'), op.d('nature'), op.d('montant'),
          op.d('services'), op.d('motif'), nom]);
  }

  @override
  void annuler(Base base, Operation cible, Operation annulation) => base.exec('UPDATE accords SET annule=1 WHERE uuid_op=?', [cible.uuid]);
}

String libelleAccord(Ligne a) {
  final n = Accords.natures[a['nature']] ?? '${a['nature']}';
  return (a['montant'] as int) > 0 ? '$n : ${fcfa(a['montant'] as int)}' : n;
}
