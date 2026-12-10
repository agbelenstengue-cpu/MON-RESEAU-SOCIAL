/// Relevé des ventes (produits et services) et fiche de stock.
library;

import 'dart:convert';

import '../modules/kiosques/kiosques.dart';
import '../modules/stocks/stocks.dart';
import '../modules/tresorerie/tresorerie.dart';
import '../noyau/base.dart';
import '../noyau/outils.dart';
import 'modele.dart';

class EtatsVentes {
  /// Relevé journalier simple : chaque encaissement et chaque décaissement
  /// de la journée, en gros caractères, avec les totaux et les soldes.
  static Rapport encaissementsDecaissements(Base b, String date, {String? entite}) {
    final mvts = b.lignes(
        'SELECT m.*, t.libelle AS compte, t.entite FROM mouvements_tresorerie m JOIN tresoreries t ON t.id=m.tresorerie '
        "WHERE m.date=? ${entite != null ? 'AND t.entite=?' : ''} ORDER BY m.horodatage, m.id",
        [date, ?entite]);
    String libelle(Ligne m) {
      final op = m['uuid_op'] == null ? null : b.ligne('SELECT type, donnees FROM operations WHERE uuid=?', [m['uuid_op']]);
      if (op != null && op['type'] == 'acte') {
        final d = jsonDecode(op['donnees'] as String) as Map;
        final actes = (d['lignes'] as List).cast<Map>().map((l) => l['libelle']).join(', ');
        return '$actes${d['client'] != null ? ' (${d['client']})' : ''}';
      }
      return m['libelle'] as String;
    }

    final entrees = [for (final m in mvts) if ((m['montant'] as int) > 0) m];
    final sorties = [for (final m in mvts) if ((m['montant'] as int) < 0) m];
    List<Object?> ligne(Ligne m) => [
          heureFr(DateTime.parse(m['horodatage'] as String)),
          m['piece'] ?? '',
          libelle(m),
          '${m['compte']}${entite == null ? ' (${m['entite'] == 'CS' ? 'MC' : 'ONG'})' : ''}',
          (m['montant'] as int).abs(),
        ];
    const colonnes = [
      Colonne('Heure', poids: 0.7),
      Colonne('Pièce', poids: 1.6),
      Colonne('Libellé', poids: 3.4),
      Colonne('Caisse ou compte', poids: 1.6),
      Colonne('Montant', type: TypeColonne.montant),
    ];
    final te = entrees.fold<int>(0, (t, m) => t + (m['montant'] as int));
    final ts = sorties.fold<int>(0, (t, m) => t - (m['montant'] as int));
    final tresos = b.lignes("SELECT * FROM tresoreries WHERE actif=1 ${entite != null ? 'AND entite=?' : ''} ORDER BY entite, centrale DESC, id", [?entite]);
    return Rapport(
      titre: 'Encaissements et décaissements',
      periode: 'Journée du ${dateFr(depuisIso(date))}',
      zoom: 1.5,
      sections: [
        Section(titre: 'Encaissements (argent entré)', colonnes: colonnes, lignes: [for (final m in entrees) ligne(m)]),
        Section(titre: 'Décaissements (argent sorti)', colonnes: colonnes, lignes: [for (final m in sorties) ligne(m)]),
        Section(titre: 'Soldes en fin de journée', colonnes: const [Colonne('Caisse ou compte', poids: 3), Colonne('Solde', type: TypeColonne.montant)], lignes: [
          for (final t in tresos)
            if (Tresorerie.solde(b, t['id'] as String, jusquau: date) != 0 || t['centrale'] == 1)
              ['${t['libelle']} (${t['entite'] == 'CS' ? 'Medical Center' : 'ONG'})', Tresorerie.solde(b, t['id'] as String, jusquau: date)]
        ]),
      ],
      synthese: [
        ('Total encaissé', fcfa(te)),
        ('Total décaissé', fcfa(ts)),
        ('Différence de la journée', fcfa(te - ts)),
      ],
      signatures: const ['Le caissier', 'Le comptable'],
    );
  }

  /// Situation des kiosques : argent remis, achats, versements, résultat,
  /// argent restant au kiosque ; puis le détail de chaque kiosque.
  static Rapport kiosques(Base b, Periode p) {
    final ks = Kiosques.liste(b);
    final sections = <Section>[
      Section(titre: 'Synthèse', colonnes: const [
        Colonne('Kiosque', poids: 2),
        Colonne('Argent remis', type: TypeColonne.montant),
        Colonne('Achats', type: TypeColonne.montant),
        Colonne('Versements', type: TypeColonne.montant),
        Colonne('Résultat', type: TypeColonne.montant),
        Colonne('Reste au kiosque', type: TypeColonne.montant),
        Colonne('Reste à verser', type: TypeColonne.montant),
      ], lignes: [
        for (final k in ks)
          () {
            final x = Kiosques.situation(b, k['code'] as String, p.du, p.au);
            final v = Kiosques.aVerser(b, k['code'] as String, jusquau: p.au);
            return [k['libelle'], x['remis'], x['achats'], x['verse'], x['resultat'], x['en_main'], v['reste']];
          }()
      ]),
    ];
    for (final k in ks) {
      final code = k['code'] as String;
      final lignes = <List<Object?>>[
        for (final m in b.lignes(
            "SELECT date, piece, libelle, montant FROM mouvements_tresorerie WHERE tresorerie=? AND date BETWEEN ? AND ? AND montant>0 ORDER BY date, id",
            ['CS-$code', p.du, p.au]))
          [m['date'], m['piece'] ?? '', 'Argent remis', m['montant'], null, null],
        for (final d in b.lignes(
            "SELECT date, piece, motif, beneficiaire, montant FROM depenses WHERE activite=? AND date BETWEEN ? AND ? AND annule=0 AND statut='payee' ORDER BY date",
            [code, p.du, p.au]))
          [d['date'], d['piece'], 'Achat : ${d['motif']} (${d['beneficiaire']})', null, d['montant'], null],
        for (final o in b.lignes(
            "SELECT date_op, piece, donnees FROM operations WHERE type='kiosque_remise' AND json_extract(donnees,'\$.kiosque')=? "
            'AND date_op BETWEEN ? AND ? AND uuid NOT IN (SELECT uuid_annule FROM annulations) ORDER BY date_op',
            [code, p.du, p.au]))
          () {
            final d = jsonDecode(o['donnees'] as String) as Map;
            return [o['date_op'], '', 'Confié : ${d['quantite']} ${d['unite']} de ${d['designation']} à ${fcfa(d['prix'] as int)} (à verser ${fcfa(d['attendu'] as int)})', null, null, null];
          }(),
        for (final o in b.lignes(
            "SELECT date_op, piece, donnees FROM operations WHERE type='kiosque_versement' AND json_extract(donnees,'\$.kiosque')=? "
            'AND date_op BETWEEN ? AND ? AND uuid NOT IN (SELECT uuid_annule FROM annulations) ORDER BY date_op',
            [code, p.du, p.au]))
          () {
            final d = jsonDecode(o['donnees'] as String) as Map;
            return [o['date_op'], o['piece'], 'Versement${(d['periode'] as String?)?.isNotEmpty == true ? ' (${d['periode']})' : ''}', null, null, d['montant']];
          }(),
      ]..sort((a, c) => '${a[0]}${a[1]}'.compareTo('${c[0]}${c[1]}'));
      sections.add(Section(titre: k['libelle'] as String, colonnes: const [
        Colonne('Date', poids: 1),
        Colonne('Pièce', poids: 1.8),
        Colonne('Libellé', poids: 3),
        Colonne('Argent remis', type: TypeColonne.montant),
        Colonne('Achats', type: TypeColonne.montant),
        Colonne('Versements', type: TypeColonne.montant),
      ], lignes: [
        for (final l in lignes) [dateFr(depuisIso(l[0] as String)), ...l.sublist(1)]
      ]));
    }
    return Rapport(titre: 'Situation des kiosques', periode: p.libelle, paysage: true, sections: sections);
  }

  /// Toutes les ventes de la période : produits (miel, remèdes,
  /// médicaments) et services (massages, consultations…), avec un
  /// récapitulatif par article et par moyen de paiement.
  static Rapport releve(Base b, Periode p, {String? activite, bool produits = true, bool services = true}) {
    final lignes = <List<Object?>>[];
    if (produits) {
      for (final o in b.lignes(
          "SELECT o.* FROM operations o WHERE o.type='stock_sortie' AND o.date_op BETWEEN ? AND ? "
          "AND json_extract(o.donnees,'\$.type')='vente' AND o.uuid NOT IN (SELECT uuid_annule FROM annulations) ORDER BY o.date_op, o.seq",
          [p.du, p.au])) {
        final d = jsonDecode(o['donnees'] as String) as Map;
        final client = d['client'] ?? (d['patient'] == null ? 'Client divers' : _patient(b, d['patient'] as String));
        final parProduit = <String, List<Map>>{};
        for (final l in (d['lignes'] as List).cast<Map>()) {
          parProduit.putIfAbsent(l['designation'] as String, () => []).add(l);
        }
        for (final e in parProduit.entries) {
          final q = e.value.fold<int>(0, (t, l) => t + (l['quantite'] as int));
          final m = e.value.fold<int>(0, (t, l) => t + montantLigne(l));
          final vente = e.value.first['vente'] as String?;
          lignes.add([o['date_op'], o['piece'], client, vente == null ? e.key : '${e.key} ($vente)', q, q == 0 ? 0 : (m / q).round(), m,
            Modes.libelles[d['mode']] ?? d['mode']]);
        }
      }
    }
    if (services) {
      for (final a in b.lignes(
          'SELECT a.*, p.nom, p.prenoms FROM actes a LEFT JOIN patients p ON p.id=a.patient WHERE a.date BETWEEN ? AND ? AND a.annule=0 '
          "${activite != null ? 'AND a.activite=?' : ''} ORDER BY a.date, a.horodatage",
          [p.du, p.au, ?activite])) {
        lignes.add([
          a['date'],
          a['piece'],
          a['nom'] != null ? '${a['nom']} ${a['prenoms']}' : (a['client'] ?? 'Client divers'),
          a['libelle'],
          a['quantite'],
          a['prix_unitaire'],
          a['montant'],
          Modes.libelles[a['mode']] ?? a['mode'],
        ]);
      }
    }
    lignes.sort((x, y) => '${x[0]}${x[1]}'.compareTo('${y[0]}${y[1]}'));
    final parArticle = <String, (int, int)>{};
    final parMode = <String, int>{};
    for (final l in lignes) {
      final (q, m) = parArticle[l[3] as String] ?? (0, 0);
      parArticle[l[3] as String] = (q + (l[4] as int), m + (l[6] as int));
      parMode[l[7] as String] = (parMode[l[7] as String] ?? 0) + (l[6] as int);
    }
    final articles = parArticle.entries.toList()..sort((a, b) => b.value.$2.compareTo(a.value.$2));
    return Rapport(
      titre: 'Relevé des ventes',
      periode: p.libelle,
      paysage: true,
      sections: [
        Section(titre: 'Détail des ventes', colonnes: const [
          Colonne('Date', poids: 1),
          Colonne('Pièce', poids: 1.9),
          Colonne('Client', poids: 2),
          Colonne('Produit ou service', poids: 2.6),
          Colonne('Qté', type: TypeColonne.nombre, poids: 0.6),
          Colonne('Prix unitaire', type: TypeColonne.montant),
          Colonne('Montant', type: TypeColonne.montant),
          Colonne('Paiement', poids: 1.2),
        ], lignes: [
          for (final l in lignes) [dateFr(depuisIso(l[0] as String)), ...l.sublist(1, 8)]
        ]),
        Section(titre: 'Récapitulatif par produit et service', colonnes: const [
          Colonne('Produit ou service', poids: 3),
          Colonne('Quantité', type: TypeColonne.nombre),
          Colonne('Montant', type: TypeColonne.montant),
        ], lignes: [
          for (final a in articles) [a.key, a.value.$1, a.value.$2]
        ]),
        Section(titre: 'Par moyen de paiement', colonnes: const [Colonne('Paiement', poids: 3), Colonne('Montant', type: TypeColonne.montant)], lignes: [
          for (final e in parMode.entries) [e.key, e.value]
        ]),
      ],
      synthese: [
        ('Nombre de ventes', '${lignes.length}'),
        ('Total des ventes', fcfa(lignes.fold<int>(0, (t, l) => t + (l[6] as int)))),
      ],
    );
  }

  static String _patient(Base b, String id) {
    final p = b.ligne('SELECT nom, prenoms FROM patients WHERE id=?', [id]);
    return p == null ? '' : '${p['nom']} ${p['prenoms']}';
  }

  static const _natures = {
    'achat': 'Achat',
    'don': 'Don',
    'retour': 'Retour',
    'vente': 'Vente',
    'delivrance_sejour': 'Délivrance (hospitalisation)',
    'delivrance_desintox': 'Délivrance (désintoxication)',
    'distribution': 'Distribution gratuite',
    'consommation': 'Consommation',
    'peremption': 'Péremption',
    'casse': 'Casse',
    'perte': 'Perte',
    'inventaire': 'Écart d’inventaire',
  };

  /// Fiche de stock : pour chaque produit, date, pièce, libellé, entrée,
  /// sortie et stock restant, avec la valeur.
  static Rapport ficheStock(Base b, String? stock, Periode p, {String? produit}) {
    final produits = b.lignes(
        'SELECT * FROM produits WHERE actif=1 ${stock != null ? 'AND stock=?' : ''} ${produit != null ? 'AND code=?' : ''} ORDER BY stock, designation',
        [?stock, ?produit]);
    final sections = <Section>[];
    for (final pr in produits) {
      final initial = b.entier('SELECT COALESCE(SUM(quantite),0) FROM mouvements_stock WHERE produit=? AND annule=0 AND date<?', [pr['code'], p.du]);
      final mvts = b.lignes(
          'SELECT * FROM mouvements_stock WHERE produit=? AND annule=0 AND date BETWEEN ? AND ? ORDER BY date, horodatage, id', [pr['code'], p.du, p.au]);
      if (mvts.isEmpty && initial == 0) continue;
      var solde = initial;
      final lignes = <List<Object?>>[
        [dateFr(depuisIso(p.du)), '', 'Stock au début de la période', null, null, initial, null],
      ];
      for (final m in mvts) {
        final q = m['quantite'] as int;
        solde += q;
        lignes.add([
          dateFr(depuisIso(m['date'] as String)),
          m['reference'] ?? '',
          _natures[m['type']] ?? m['type'],
          q > 0 ? q : null,
          q < 0 ? -q : null,
          solde,
          m['cout_unitaire'],
        ]);
      }
      sections.add(Section(
        titre: '${pr['designation']} (${pr['unite']})',
        colonnes: const [
          Colonne('Date', poids: 1),
          Colonne('Pièce', poids: 1.9),
          Colonne('Libellé', poids: 2.4),
          Colonne('Entrée', type: TypeColonne.nombre, poids: 0.8),
          Colonne('Sortie', type: TypeColonne.nombre, poids: 0.8),
          Colonne('Stock', poids: 0.8),
          Colonne('Coût unitaire', type: TypeColonne.montant),
        ],
        lignes: lignes,
        total: ['TOTAL', null, null, mvts.where((m) => (m['quantite'] as int) > 0).fold<int>(0, (t, m) => t + (m['quantite'] as int)),
          mvts.where((m) => (m['quantite'] as int) < 0).fold<int>(0, (t, m) => t - (m['quantite'] as int)), solde, null],
      ));
    }
    return Rapport(
      titre: 'Fiche de stock',
      periode: p.libelle,
      paysage: true,
      sections: sections.isEmpty ? [Section(colonnes: const [Colonne('Aucun mouvement sur la période', poids: 6)], lignes: const [], totaliser: false)] : sections,
    );
  }
}
