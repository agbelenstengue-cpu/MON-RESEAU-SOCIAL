/// Relevé des ventes (produits et services) et fiche de stock.
library;

import 'dart:convert';

import '../modules/tresorerie/tresorerie.dart';
import '../noyau/base.dart';
import '../noyau/outils.dart';
import 'modele.dart';

class EtatsVentes {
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
          final pu = e.value.first['prix'] as int;
          lignes.add([o['date_op'], o['piece'], client, e.key, q, pu, q * pu, Modes.libelles[d['mode']] ?? d['mode']]);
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
