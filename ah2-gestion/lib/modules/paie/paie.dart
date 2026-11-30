/// Personnel et paie (§6.12) : dossiers des employés (salariés et bénévoles
/// indemnisés), rubriques de cotisations datées et paramétrables (aucun taux
/// codé en dur), avances déduites automatiquement, bulletins, livre de paie,
/// écritures, paiement des salaires, congés.
library;

import 'dart:convert';

import '../../noyau/base.dart';
import '../../noyau/operations.dart';
import '../../noyau/outils.dart';
import '../../noyau/session.dart';
import '../comptabilite/moteur.dart';
import '../parametrage/parametrage.dart';
import '../tresorerie/tresorerie.dart';

/// Personnel enregistré d'office (état des salaires de novembre 2026).
/// [matricule, nom, salaire, dette avant novembre, retenue mensuelle, actif, responsable, entité (CS par défaut)]
const salariesInitiaux = [
  ['H2H001', 'Dr NZOUKANG Ulrich', 150000, 0, 0, 1, 0],
  ['H2H002', 'YIKILA Enestine', 85000, 0, 0, 1, 0],
  ['H2H003', 'Prof NOUMBISIE', 100000, 0, 0, 1, 0],
  ['H2H004', 'TCHOUKA Stéphane', 70000, 0, 0, 1, 0],
  ['H2H005', 'KONGNYUY Shella', 80000, 0, 0, 1, 0],
  ['H2H006', 'WIRBA Marion', 80000, 0, 0, 1, 0],
  ['H2H007', 'WIRAMOOH D. Catherine', 50000, 0, 0, 1, 0],
  ['H2H008', 'OGIDI Martin', 50000, 0, 0, 1, 0],
  ['H2H009', 'BANGO Elvis', 50000, 74350, 10000, 1, 0],
  ['H2H010', 'SAHLA Silas', 55000, 0, 0, 1, 0],
  ['H2H011', 'NGWABUE Helen', 40000, 0, 0, 1, 0],
  ['H2H012', 'NJAPCHA Clément', 100000, 0, 0, 1, 1, 'ONG'],
  ['H2H013', 'ATANGANA Cédric', 100000, 0, 0, 1, 0],
  ['H2H014', 'PETUHLA PENWI', 40000, 5925, 5925, 1, 0],
  ['H2H015', 'MANGA Henry', 80000, 0, 0, 1, 0],
  ['H2H017', 'KUIESSU Elizabeth', 50000, 0, 0, 1, 0],
  ['H2H019', 'Rev. Peter NILLONG', 0, 0, 0, 1, 1],
  ['H2H020', 'KONGLIM Mérabelle', 70000, 0, 0, 1, 0],
  ['H2H021', 'FOSSONG NCHAFACK', 70000, 0, 0, 1, 0],
  ['H2H022', 'YONDJANG Éléonore', 80000, 0, 0, 1, 0],
  ['H2H023', 'LABOU Francis', 70000, 120000, 30000, 1, 0],
  ['H2H024', 'Hervé NGOUNE', 70000, 0, 0, 1, 0],
  ['H2H025', 'Quinta DUMA', 70000, 0, 0, 0, 0],
  ['H2H026', 'Joy OJIBO', 70000, 0, 0, 0, 0],
  ['H2H027', 'NDARANG Charles', 50000, 120000, 20000, 1, 0],
  ['H2H028', 'MBOGNING KOUTIA', 50000, 0, 0, 1, 0],
  ['H2H029', 'BIME Brenda', 50000, 0, 0, 0, 0],
  ['H2H030', 'YONGTOMOH Nayah', 50000, 0, 0, 0, 0],
  ['H2H031', 'BONGMOYONG Amandi', 50000, 0, 0, 0, 0],
  ['H2H032', 'Frank KAMGA', 70000, 0, 0, 1, 0],
];

class Paie {
  /// Enregistre une fois pour toutes le personnel de la structure (sans
  /// doublon : un matricule ou un nom déjà présent est laissé tel quel) et
  /// renumérote les anciens matricules au format H2H.
  static int importerSalariesInitiaux(Session s) {
    final b = s.base;
    if (b.param('salaries_initiaux', '0') == '1' || b.param('demonstration', '0') == '1') return 0;
    var n = 0;
    b.transaction(() {
      for (final e in b.lignes("SELECT * FROM employes WHERE matricule NOT LIKE 'H2H%'")) {
        enregistrerEmploye(s,
            id: e['id'] as String, nom: e['nom'] as String, entite: e['entite'] as String, poste: e['poste'] as String,
            activite: e['activite'] as String?, embauche: e['embauche'] as String?, contrat: e['contrat'] as String, statut: e['statut'] as String,
            salaireBase: e['salaire_base'] as int, primes: e['primes'] as int, cnps: e['cnps'] as String, paiement: e['paiement'] as String,
            actif: e['actif'] == 1, matricule: prochainMatricule(b), cni: e['cni'] as String);
      }
      final noms = {for (final e in b.lignes('SELECT nom FROM employes')) (e['nom'] as String).toUpperCase()};
      for (final x in salariesInitiaux) {
        final mat = x[0] as String, nom = x[1] as String;
        if (noms.contains(nom.toUpperCase()) || b.valeur('SELECT 1 FROM employes WHERE matricule=?', [mat]) != null) continue;
        final id = enregistrerEmploye(s,
                nom: nom, entite: x.length > 7 ? x[7] as String : 'CS', salaireBase: x[2] as int, actif: x[5] == 1, matricule: mat, responsable: x[6] == 1, retenueMensuelle: x[4] as int)
            .d<String>('id');
        if ((x[3] as int) > 0) pret(s, employe: id, montant: x[3] as int, motif: 'Dette au 31/10/2026 (reprise)');
        n++;
      }
      b.definirParam('salaries_initiaux', '1');
    });
    return n;
  }

  // ------------------------------------------------------------ rubriques (paramétrage)
  static void enregistrerRubrique(Session s,
          {required String code,
          required String libelle,
          required String nature,
          required String organisme,
          required int taux,
          int plafond = 0,
          String? depuis}) =>
      Parametrage.modifier(s, 'paie', 'rubrique:$code', () {
        if (!['retenue_salariale', 'charge_patronale'].contains(nature)) throw const RegleMetier('Nature : retenue_salariale ou charge_patronale.');
        if (!['CNPS', 'ETAT'].contains(organisme)) throw const RegleMetier('Organisme : CNPS ou ETAT.');
        if (taux < 0 || plafond < 0) throw const RegleMetier('Taux et plafond positifs.');
        final d = depuis ?? '${dateIso(s.base.maintenant).substring(0, 7)}-01';
        s.base.exec(
            'INSERT INTO rubriques_paie(code, depuis, libelle, nature, organisme, taux, plafond) VALUES (?,?,?,?,?,?,?) '
            'ON CONFLICT(code, depuis) DO UPDATE SET libelle=excluded.libelle, nature=excluded.nature, organisme=excluded.organisme, '
            'taux=excluded.taux, plafond=excluded.plafond, actif=1',
            [code.trim().toUpperCase(), d, libelle.trim(), nature, organisme, taux, plafond]);
      }, nouveau: {'libelle': libelle, 'taux': taux, 'plafond': plafond});

  /// Rubriques en vigueur pour une période (la plus récente version de chaque code).
  static List<Ligne> rubriques(Base b, String periode) => b.lignes(
      "SELECT r.* FROM rubriques_paie r WHERE r.actif=1 AND r.depuis = (SELECT MAX(depuis) FROM rubriques_paie x WHERE x.code=r.code AND x.depuis <= ?) "
      "ORDER BY r.nature DESC, r.code",
      ['$periode-31']);

  // ------------------------------------------------------------ employés
  static Operation enregistrerEmploye(Session s,
      {String? id,
      required String nom,
      required String entite,
      String poste = '',
      String? activite,
      String? embauche,
      String contrat = '',
      String statut = 'salarie',
      required int salaireBase,
      int primes = 0,
      String cnps = '',
      String paiement = '',
      bool actif = true,
      String? matricule,
      String cni = '',
      bool responsable = false,
      int retenueMensuelle = 0}) {
    final b = s.base;
    return b.transaction(() {
      if (nom.trim().isEmpty) throw const RegleMetier("Le nom de l'employé est obligatoire.");
      if (!['salarie', 'benevole'].contains(statut)) throw const RegleMetier('Statut : salarié ou bénévole indemnisé.');
      if (!['CS', 'ONG'].contains(entite)) throw const RegleMetier('Entité : Medical Center ou ONG.');
      if (salaireBase < 0 || primes < 0 || retenueMensuelle < 0) throw const RegleMetier('Montants invalides.');
      final existant = id == null ? null : b.ligne('SELECT * FROM employes WHERE id=?', [id]);
      final m = (matricule ?? '').trim().toUpperCase();
      final mat = m.isNotEmpty ? m : (existant?['matricule'] as String? ?? prochainMatricule(b));
      if (b.valeur('SELECT 1 FROM employes WHERE matricule=? AND id<>?', [mat, id ?? '']) != null) {
        throw RegleMetier('Le matricule $mat est déjà attribué.');
      }
      final matricule0 = mat;
      return Operations.enregistrer(s, type: 'employe', entite: entite, donnees: {
        'id': id ?? b.nouvelUuid(),
        'matricule': matricule0,
        'cni': cni.trim(),
        'responsable': responsable ? 1 : 0,
        'retenue_mensuelle': retenueMensuelle,
        'nom': nom.trim(),
        'poste': poste,
        'activite': activite,
        'entite': entite,
        'embauche': embauche,
        'contrat': contrat,
        'statut': statut,
        'salaire_base': salaireBase,
        'primes': primes,
        'cnps': cnps,
        'paiement': paiement,
        'actif': actif ? 1 : 0,
      });
    });
  }

  /// Matricule suivant : H2H001, H2H002… (un seul registre pour le centre et l'ONG).
  static String prochainMatricule(Base b) {
    var max = 0;
    for (final r in b.lignes("SELECT matricule FROM employes WHERE matricule LIKE 'H2H%'")) {
      final n = int.tryParse((r['matricule'] as String).substring(3)) ?? 0;
      if (n > max) max = n;
    }
    return 'H2H${(max + 1).toString().padLeft(3, '0')}';
  }

  /// Employés dans l'ordre du tableau : le responsable en tête, puis par matricule.
  static List<Ligne> employes(Base b, String? entite, {bool actifs = false}) => b.lignes(
      'SELECT * FROM employes WHERE 1=1 ${entite != null ? 'AND entite=?' : ''} ${actifs ? 'AND actif=1' : ''} '
      'ORDER BY entite, responsable DESC, actif DESC, matricule',
      [?entite]);

  /// Dette de l'employé envers la structure (prêts non encore retenus).
  static int detteEnCours(Base b, String employe) {
    var t = 0;
    for (final ent in ['CS', 'ONG']) {
      t += Moteur.solde(b, ent, '4212', tiers: employe);
    }
    return t;
  }

  /// Prêt à un employé (sortie d'argent), ou reprise d'une dette ancienne sans
  /// mouvement d'argent ([mode] nul).
  static Operation pret(Session s, {required String employe, required int montant, String? mode, String? reference, String motif = ''}) {
    final b = s.base;
    return b.transaction(() {
      final e = b.ligne('SELECT * FROM employes WHERE id=?', [employe]) ?? (throw const RegleMetier('Employé introuvable.'));
      if (montant <= 0) throw const RegleMetier('Montant invalide.');
      final treso = mode == null ? null : Tresorerie.pourMode(b, e['entite'] as String, mode);
      if (mode != null) Tresorerie.verifierReference(mode, reference);
      return Operations.enregistrer(s, type: 'pret_employe', entite: e['entite'] as String, typePiece: mode == null ? null : 'AVS', donnees: {
        'employe': employe,
        'montant': montant,
        'tresorerie': treso,
        'reference': reference,
        'motif': motif,
      });
    });
  }

  static int avancesEnCours(Base b, String employe) => Moteur.solde(b, b.valeur('SELECT entite FROM employes WHERE id=?', [employe]) as String? ?? 'CS', '4211', tiers: employe);

  static Operation avance(Session s, {required String employe, required int montant, String mode = Modes.especes, String? reference}) {
    final b = s.base;
    return b.transaction(() {
      final e = b.ligne('SELECT * FROM employes WHERE id=? AND actif=1', [employe]) ?? (throw const RegleMetier('Employé introuvable.'));
      if (montant <= 0) throw const RegleMetier('Montant invalide.');
      final treso = Tresorerie.pourMode(b, e['entite'] as String, mode);
      Tresorerie.verifierReference(mode, reference);
      Tresorerie.verifierDisponible(b, treso, montant);
      return Operations.enregistrer(s, type: 'avance_salaire', entite: e['entite'] as String, typePiece: 'AVS', donnees: {
        'employe': employe,
        'montant': montant,
        'tresorerie': treso,
        'reference': reference,
      });
    });
  }

  /// Calcule la paie d'un mois pour une entité. [variables] : éléments du
  /// mois par employé (primes exceptionnelles, retenues diverses).
  static Operation calculer(Session s,
      {required String entite,
      required String periode,
      Map<String, (int, int)> variables = const {},
      Map<String, int> sanctions = const {},
      Map<String, int> retenuesDette = const {}}) {
    final b = s.base;
    return b.transaction(() {
      if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(periode)) throw const RegleMetier('Période : AAAA-MM.');
      if (b.valeur('SELECT 1 FROM bulletins WHERE periode=? AND annule=0 AND employe IN (SELECT id FROM employes WHERE entite=?)', [periode, entite]) != null) {
        throw RegleMetier('La paie de $periode est déjà calculée pour cette entité (annulez-la pour la refaire).');
      }
      final employes = Paie.employes(b, entite, actifs: true);
      if (employes.isEmpty) throw const RegleMetier('Aucun employé actif.');
      final rubs = rubriques(b, periode);
      final bulletins = <Map<String, Object?>>[];
      for (final e in employes) {
        final (primesVar, retenuesDiv) = variables[e['id']] ?? (0, 0);
        final salaire = (e['salaire_base'] as int) + (e['primes'] as int) + primesVar;
        final sanction = (sanctions[e['id']] ?? 0).clamp(0, salaire);
        final brut = salaire - sanction;
        final lignes = <Map<String, Object?>>[];
        var retenues = 0, patronales = 0, cnpsSal = 0, etatSal = 0, cnpsPat = 0, etatPat = 0;
        if (e['statut'] == 'salarie') {
          for (final r in rubs) {
            final plafond = r['plafond'] as int;
            final base = plafond > 0 && brut > plafond ? plafond : brut;
            final montant = (base * (r['taux'] as int) / 10000).round();
            if (montant == 0) continue;
            lignes.add({'code': r['code'], 'libelle': r['libelle'], 'nature': r['nature'], 'organisme': r['organisme'], 'base': base, 'taux': r['taux'], 'montant': montant});
            if (r['nature'] == 'retenue_salariale') {
              retenues += montant;
              r['organisme'] == 'CNPS' ? cnpsSal += montant : etatSal += montant;
            } else {
              patronales += montant;
              r['organisme'] == 'CNPS' ? cnpsPat += montant : etatPat += montant;
            }
          }
        }
        retenues += retenuesDiv;
        final avances = avancesEnCours(b, e['id'] as String);
        final netAvant = brut - retenues;
        final deduit = avances > netAvant ? (netAvant > 0 ? netAvant : 0) : avances;
        final dette = detteEnCours(b, e['id'] as String);
        final voulu = retenuesDette[e['id']] ?? (e['retenue_mensuelle'] as int);
        final resteNet = netAvant - deduit;
        var retenueDette = voulu.clamp(0, dette);
        if (retenueDette > resteNet) retenueDette = resteNet > 0 ? resteNet : 0;
        bulletins.add({
          'employe': e['id'],
          'nom': e['nom'],
          'base': e['salaire_base'],
          'primes': (e['primes'] as int) + primesVar,
          'brut': brut,
          'lignes': lignes,
          'retenues_diverses': retenuesDiv,
          'retenues': retenues,
          'cnps_salarial': cnpsSal,
          'etat_salarial': etatSal,
          'cnps_patronal': cnpsPat,
          'etat_patronal': etatPat,
          'patronales': patronales,
          'avances': deduit,
          'salaire': salaire,
          'sanction': sanction,
          'dette_avant': dette,
          'dette_retenue': retenueDette,
          'net': netAvant - deduit - retenueDette,
        });
      }
      return Operations.enregistrer(s, type: 'paie_mois', entite: entite, typePiece: 'PAIE', donnees: {'periode': periode, 'bulletins': bulletins});
    });
  }

  /// Net restant à payer à un employé (compte 4221).
  static int netAPayer(Base b, String entite, String employe) => -Moteur.solde(b, entite, '4221', tiers: employe);

  /// Paiement des salaires nets d'un mois.
  static Operation payer(Session s,
      {required String entite, required String periode, String mode = Modes.virement, String? reference, List<String>? employes}) {
    final b = s.base;
    return b.transaction(() {
      final dus = <Map<String, Object?>>[];
      for (final bu in b.lignes('SELECT b.employe FROM bulletins b JOIN employes e ON e.id=b.employe WHERE b.periode=? AND b.annule=0 AND e.entite=?', [periode, entite])) {
        if (employes != null && !employes.contains(bu['employe'])) continue;
        final n = netAPayer(b, entite, bu['employe'] as String);
        if (n > 0) dus.add({'employe': bu['employe'], 'montant': n});
      }
      if (dus.isEmpty) throw const RegleMetier('Aucun salaire restant à payer pour cette période.');
      final total = dus.fold<int>(0, (t, d) => t + (d['montant'] as int));
      final treso = Tresorerie.pourMode(b, entite, mode);
      Tresorerie.verifierReference(mode, reference);
      Tresorerie.verifierDisponible(b, treso, total);
      return Operations.enregistrer(s, type: 'paiement_salaires', entite: entite, typePiece: 'DEC', donnees: {
        'periode': periode,
        'paiements': dus,
        'total': total,
        'tresorerie': treso,
        'reference': reference,
      });
    });
  }

  /// Annule la paie calculée d'un mois (pour la refaire), tant qu'aucun salaire n'est payé.
  static Operation annulerPaie(Session s, {required String entite, required String periode, String motif = 'Paie à refaire'}) {
    final b = s.base;
    final uuid = b.valeur(
            'SELECT DISTINCT b.uuid_op FROM bulletins b JOIN employes e ON e.id=b.employe WHERE b.periode=? AND b.annule=0 AND e.entite=?',
            [periode, entite]) as String? ??
        (throw const RegleMetier("La paie de ce mois n'est pas calculée."));
    final payes = b.lignes(
        "SELECT uuid FROM operations WHERE type='paiement_salaires' AND entite=? AND json_extract(donnees,'\$.periode')=? "
        'AND uuid NOT IN (SELECT uuid_annule FROM annulations)',
        [entite, periode]);
    if (payes.isNotEmpty) throw const RegleMetier('Des salaires de ce mois sont déjà payés : annulez d’abord ces paiements.');
    return Operations.annuler(s, uuid, motif);
  }

  static Operation conge(Session s, {required String employe, required String debut, required String fin, String motif = ''}) {
    final e = s.base.ligne('SELECT * FROM employes WHERE id=?', [employe]) ?? (throw const RegleMetier('Employé introuvable.'));
    if (fin.compareTo(debut) < 0) throw const RegleMetier('La fin du congé précède son début.');
    return Operations.enregistrer(s, type: 'conge', entite: e['entite'] as String, donnees: {'employe': employe, 'debut': debut, 'fin': fin, 'motif': motif});
  }

  static void declarer() {
    Operations.declarer(_Employe());
    Operations.declarer(_Avance());
    Operations.declarer(_Pret());
    Operations.declarer(_PaieMois());
    Operations.declarer(_Paiement());
    Operations.declarer(_Conge());
  }
}

class _Employe extends TypeOperation {
  @override
  String get type => 'employe';
  @override
  String get module => 'paie';
  @override
  String get libelle => 'Dossier employé';
  @override
  bool get annulable => false;
  @override
  void appliquer(Base base, Operation op) {
    final d = op.donnees;
    base.exec(
        'INSERT INTO employes(id, matricule, nom, poste, activite, entite, embauche, contrat, statut, salaire_base, primes, cnps, paiement, actif, uuid_op, '
        'cni, responsable, retenue_mensuelle) '
        'VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET nom=excluded.nom, poste=excluded.poste, activite=excluded.activite, '
        'embauche=excluded.embauche, contrat=excluded.contrat, statut=excluded.statut, salaire_base=excluded.salaire_base, primes=excluded.primes, '
        'cnps=excluded.cnps, paiement=excluded.paiement, actif=excluded.actif, uuid_op=excluded.uuid_op, matricule=excluded.matricule, '
        'entite=excluded.entite, cni=excluded.cni, responsable=excluded.responsable, retenue_mensuelle=excluded.retenue_mensuelle',
        [d['id'], d['matricule'], d['nom'], d['poste'], d['activite'], d['entite'], d['embauche'], d['contrat'], d['statut'], d['salaire_base'],
          d['primes'], d['cnps'], d['paiement'], d['actif'], op.uuid, d['cni'] ?? '', d['responsable'] ?? 0, d['retenue_mensuelle'] ?? 0]);
  }
}

class _Avance extends TypeOperation {
  @override
  String get type => 'avance_salaire';
  @override
  String get module => 'paie';
  @override
  String get libelle => 'Avance sur salaire';
  @override
  String? refusAnnulation(Base base, Operation cible) {
    final deja = base.valeur(
        "SELECT periode FROM bulletins WHERE employe=? AND annule=0 AND periode>=? AND json_extract(detail,'\$.avances')>0 ORDER BY periode LIMIT 1",
        [cible.d('employe'), cible.dateOp.substring(0, 7)]);
    return deja == null ? null : 'Cette avance est déjà déduite de la paie de $deja : utilisez d’abord « Annuler et refaire » sur cette paie.';
  }

  @override
  void appliquer(Base base, Operation op) {
    final m = op.d<int>('montant');
    final treso = op.d<String>('tresorerie');
    final nom = base.valeur('SELECT nom FROM employes WHERE id=?', [op.d('employe')]) ?? '';
    Moteur.generer(base, op, 'avance_salaire', total: m, variables: Tresorerie.variables(base, treso), tiers: op.d('employe'), libelle: 'Avance sur salaire $nom');
    Tresorerie.mouvement(base, op, treso, -m, 'Avance sur salaire $nom', reference: op.d('reference'));
  }
}

class _Pret extends TypeOperation {
  @override
  String get type => 'pret_employe';
  @override
  String get module => 'paie';
  @override
  String get libelle => 'Prêt ou dette du personnel';
  @override
  void appliquer(Base base, Operation op) {
    final m = op.d<int>('montant');
    final treso = op.d<String?>('tresorerie');
    final nom = base.valeur('SELECT nom FROM employes WHERE id=?', [op.d('employe')]) ?? '';
    if (treso == null) {
      Moteur.generer(base, op, 'reprise_dette_employe', total: m, tiers: op.d('employe'), libelle: 'Dette de $nom (reprise)');
    } else {
      Moteur.generer(base, op, 'pret_employe', total: m, variables: Tresorerie.variables(base, treso), tiers: op.d('employe'), libelle: 'Prêt à $nom');
      Tresorerie.mouvement(base, op, treso, -m, 'Prêt à $nom', reference: op.d('reference'));
    }
  }
}

class _PaieMois extends TypeOperation {
  @override
  String get type => 'paie_mois';
  @override
  String get module => 'paie';
  @override
  String get libelle => 'Paie du mois';

  @override
  void appliquer(Base base, Operation op) {
    final periode = op.d<String>('periode');
    final fin = Periode0.fin(periode);
    for (final bu in op.d<List>('bulletins').cast<Map>()) {
      final e = bu['employe'] as String;
      base.exec(
          'INSERT INTO bulletins(id, uuid_op, employe, periode, brut, retenues, avances, net, patronales, detail) VALUES (?,?,?,?,?,?,?,?,?,?) '
          'ON CONFLICT(id) DO UPDATE SET uuid_op=excluded.uuid_op, brut=excluded.brut, retenues=excluded.retenues, avances=excluded.avances, '
          'net=excluded.net, patronales=excluded.patronales, detail=excluded.detail, annule=0',
          ['$e#$periode', op.uuid, e, periode, bu['brut'], bu['retenues'], bu['avances'], bu['net'], bu['patronales'], jsonEncode(bu)]);
      final lib = 'Paie $periode : ${bu['nom']}';
      void ecr(String type, Object? m) {
        if ((m as int) > 0) Moteur.generer(base, op, type, total: m, tiers: e, libelle: lib, date: fin);
      }

      ecr('paie_brut', bu['brut']);
      ecr('paie_retenues_cnps', bu['cnps_salarial']);
      ecr('paie_retenues_etat', (bu['etat_salarial'] as int) + (bu['retenues_diverses'] as int));
      ecr('paie_patronales_cnps', bu['cnps_patronal']);
      ecr('paie_patronales_etat', bu['etat_patronal']);
      ecr('paie_avances', bu['avances']);
      ecr('paie_dette', bu['dette_retenue'] ?? 0);
    }
  }

  @override
  void annuler(Base base, Operation cible, Operation annulation) => base.exec('UPDATE bulletins SET annule=1 WHERE uuid_op=?', [cible.uuid]);
}

class _Paiement extends TypeOperation {
  @override
  String get type => 'paiement_salaires';
  @override
  String get module => 'paie';
  @override
  String get libelle => 'Paiement des salaires';
  @override
  void appliquer(Base base, Operation op) {
    final treso = op.d<String>('tresorerie');
    for (final p in op.d<List>('paiements').cast<Map>()) {
      final nom = base.valeur('SELECT nom FROM employes WHERE id=?', [p['employe']]) ?? '';
      Moteur.generer(base, op, 'paiement_salaire',
          total: p['montant'] as int, variables: Tresorerie.variables(base, treso), tiers: p['employe'] as String, libelle: 'Salaire ${op.d('periode')} : $nom');
    }
    Tresorerie.mouvement(base, op, treso, -op.d<int>('total'), 'Salaires ${op.d('periode')}', reference: op.d('reference'));
  }
}

class _Conge extends TypeOperation {
  @override
  String get type => 'conge';
  @override
  String get module => 'paie';
  @override
  String get libelle => 'Congé';
  @override
  bool get horsJournee => true;
  @override
  void appliquer(Base base, Operation op) => base.exec('INSERT INTO conges(uuid_op, employe, debut, fin, motif) VALUES (?,?,?,?,?)',
      [op.uuid, op.d('employe'), op.d('debut'), op.d('fin'), op.d('motif')]);
  @override
  void annuler(Base base, Operation cible, Operation annulation) => base.exec('DELETE FROM conges WHERE uuid_op=?', [cible.uuid]);
}

class Periode0 {
  /// Dernier jour d'un mois AAAA-MM.
  static String fin(String periode) {
    final a = int.parse(periode.substring(0, 4)), m = int.parse(periode.substring(5, 7));
    return dateIso(DateTime.utc(a, m + 1, 0));
  }
}
