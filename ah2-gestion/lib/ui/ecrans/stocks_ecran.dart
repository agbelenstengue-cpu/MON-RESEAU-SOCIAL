/// Pharmacies et stocks : état du stock, ventes et sorties, entrées
/// (achats, dons), inventaire, produits, fournisseurs et commandes.
library;

import 'package:material_ui/material_ui.dart';

import '../../modules/comptabilite/moteur.dart';
import '../../modules/stocks/stocks.dart';
import '../../modules/tresorerie/tresorerie.dart';
import '../../noyau/base.dart';
import '../../noyau/outils.dart';
import '../../noyau/session.dart';
import '../../pdf/documents.dart';
import '../../rapports/etats_stocks_hospitalisation.dart';
import '../etat_app.dart';
import '../theme.dart';
import '../widgets/commun.dart';
import '../widgets/formulaire.dart';
import '../widgets/pdf_ui.dart';

const _stocks = [('PHM', 'Pharmacie moderne'), ('PHT', 'Pharmacie traditionnelle'), ('LAB', 'Réactifs du laboratoire')];

class EcranStocks extends StatefulWidget {
  const EcranStocks({super.key});
  @override
  State<EcranStocks> createState() => _EcranStocksState();
}

class _EcranStocksState extends State<EcranStocks> {
  String _stock = 'PHM';

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: ChoixPastilles<String>(options: _stocks, valeur: _stock, onChanged: (v) => setState(() => _stock = v)),
          ),
        ),
        const TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
          Tab(text: 'Stock'),
          Tab(text: 'Produits'),
          Tab(text: 'Fournisseurs et commandes'),
          Tab(text: 'Inventaire'),
        ]),
        Expanded(
          child: TabBarView(children: [
            _Etat(stock: _stock),
            _Produits(stock: _stock),
            const _Fournisseurs(),
            _Inventaire(key: ValueKey(_stock), stock: _stock),
          ]),
        ),
      ]),
    );
  }
}

class _Etat extends StatelessWidget {
  final String stock;
  const _Etat({required this.stock});

  @override
  Widget build(BuildContext context) {
    final etat = Etat.de(context);
    final b = etat.base!;
    final s = etat.session!;
    final produits = b.lignes('SELECT * FROM produits WHERE stock=? AND actif=1 ORDER BY designation', [stock]);
    final valeur = produits.fold<int>(0, (t, p) => t + Stocks.valeur(b, p['code'] as String));
    final alertes = Stocks.alertes(b);
    return ListView(padding: const EdgeInsets.all(16), children: [
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('Valeur du stock : ${fcfa(valeur)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(width: 12),
        if (s.peut('stocks', 'creer')) ...[
          if (stock != 'LAB')
            FilledButton.icon(onPressed: () => ouvrirSortieStock(context, stock: stock, type: 'vente'), icon: const Icon(Icons.point_of_sale), label: const Text('Vente')),
          OutlinedButton.icon(onPressed: () => ouvrirSortieStock(context, stock: stock), icon: const Icon(Icons.output), label: const Text('Autre sortie')),
          OutlinedButton.icon(onPressed: () => ouvrirEntreeStock(context, stock: stock), icon: const Icon(Icons.input), label: const Text('Entrée (achat, don)')),
        ],
        OutlinedButton.icon(
          onPressed: () => afficherPdf(context, () => Documents.rapport(b, EtatsStocks.etat(b, stock, dateIso(b.maintenant))), 'État du stock'),
          icon: const Icon(Icons.inventory_outlined),
          label: const Text('État du stock maintenant'),
        ),
      ]),
      if (alertes.isNotEmpty) ...[
        const SizedBox(height: 12),
        for (final a in alertes.take(8))
          Text('${a['titre']} : ${a['detail']}', style: TextStyle(color: a['niveau'] == 'rouge' ? Couleurs.baisse : Couleurs.stable)),
      ],
      const SizedBox(height: 12),
      if (produits.isEmpty) const EtatVide('Aucun produit : ajoutez-les dans l’onglet Produits.'),
      Card(
        child: Column(children: [
          for (final p in produits)
            () {
              final q = Stocks.quantite(b, p['code'] as String);
              final lots = Stocks.lots(b, p['code'] as String);
              return ListTile(
                title: Text('${p['designation']} ${p['dosage']}'.trim()),
                subtitle: Text((lots.isEmpty
                    ? 'Aucun lot en stock'
                    : lots.map((l) => 'lot ${l['lot']}${l['peremption'] != null ? ' (${dateFr(depuisIso(l['peremption'] as String))})' : ''} : ${l['quantite']}').join(' · '))
                    + ((p['prix_vente'] as int) > 0 ? ' · détail ${fcfa(p['prix_vente'] as int)}' : '')
                    + ((p['prix_gros'] as int?) != null && (p['prix_gros'] as int) > 0 ? ' · ${p['unite_gros']} ${fcfa(p['prix_gros'] as int)}' : '')),
                trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(Stocks.enBoites(p, q), style: TextStyle(fontWeight: FontWeight.bold, color: q <= (p['stock_minimum'] as int) && (p['stock_minimum'] as int) > 0 ? Couleurs.baisse : null)),
                  Text('CUMP ${fcfa(Stocks.cump(b, p['code'] as String))}', style: const TextStyle(fontSize: 12)),
                ]),
              );
            }(),
        ]),
      ),
    ]);
  }
}

class _Produits extends StatelessWidget {
  final String stock;
  const _Produits({required this.stock});

  @override
  Widget build(BuildContext context) {
    final etat = Etat.de(context);
    final b = etat.base!;
    final ok = etat.session!.peut('stocks', 'creer') && etat.estCentral;
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (ok)
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(onPressed: () => _produit(context, null), icon: const Icon(Icons.add), label: const Text('Ajouter un produit')),
        ),
      if (!etat.estCentral) const Text('Les produits se créent sur le PC central.'),
      const SizedBox(height: 8),
      Card(
        child: Column(children: [
          for (final p in b.lignes('SELECT * FROM produits WHERE stock=? ORDER BY actif DESC, designation', [stock]))
            ListTile(
              title: Text('${p['designation']}${p['actif'] == 0 ? ' (désactivé)' : ''}'),
              subtitle: Text('${p['code']} · ${p['forme']} ${p['dosage']} · prix ${fcfa(p['prix_vente'] as int)} · minimum ${p['stock_minimum']}'),
              trailing: !ok
                  ? null
                  : Wrap(children: [
                      IconButton(tooltip: 'Modifier', icon: const Icon(Icons.edit_outlined), onPressed: () => _produit(context, p)),
                      IconButton(
                        tooltip: 'Retirer',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          if (await confirmer(context, 'Retirer ${p['designation']} ?') && context.mounted) {
                            executer(context, () => Stocks.retirerProduit(etat.session!, p['code'] as String), succes: 'Produit retiré.');
                          }
                        },
                      ),
                    ]),
            ),
        ]),
      ),
    ]);
  }

  void _produit(BuildContext context, Map<String, Object?>? p) => formulaire(context, p == null ? 'Ajouter un produit' : 'Modifier le produit', [
        Champ('code', 'Code (ex. AMOX500)', initial: (p?['code'] ?? '') as String, modifiable: p == null),
        Champ('designation', 'Désignation', initial: (p?['designation'] ?? '') as String),
        Champ('forme', 'Forme (comprimé, sirop…)', initial: (p?['forme'] ?? '') as String),
        Champ('dosage', 'Dosage', initial: (p?['dosage'] ?? '') as String),
        Champ('categorie', 'Catégorie (ex. Antibiotiques)', initial: (p?['categorie'] ?? '') as String),
        Champ('unite', 'Unité de détail (plaquette, ampoule, suppositoire, flacon…)', initial: (p?['unite'] ?? 'plaquette') as String),
        Champ('unite_gros', 'Unité de gros', initial: (p?['unite_gros'] ?? 'boîte') as String),
        Champ('contenance', 'Nombre d’unités de détail par unité de gros', initial: '${p?['contenance'] ?? 1}', nombre: true),
        Champ('achat', 'Prix d’achat de l’unité de gros (FCFA)', initial: '${p?['prix_achat_gros'] ?? 0}', nombre: true),
        Champ('gros', 'Prix de vente en gros (FCFA)', initial: '${p?['prix_gros'] ?? 0}', nombre: true),
        Champ('prix', 'Prix de vente au détail (FCFA)', initial: '${p?['prix_vente'] ?? 0}', nombre: true),
        Champ('minimum', 'Stock minimum (alerte)', initial: '${p?['stock_minimum'] ?? 0}', nombre: true),
        if (stock == 'PHT') ...[
          Champ('producteur', 'Producteur ou fournisseur', initial: (p?['producteur'] ?? '') as String),
          Champ('origine', 'Origine', initial: (p?['origine'] ?? '') as String),
          Champ('preparation', 'Mode de préparation ou conditionnement', initial: (p?['preparation'] ?? '') as String),
        ],
      ], (c, v) => reussir(c, () => Stocks.enregistrerProduit(Etat.lire(c).session!,
          code: v['code']!, designation: v['designation']!, stock: stock, forme: v['forme']!, dosage: v['dosage']!, unite: v['unite']!,
          prixVente: int.tryParse(v['prix']!) ?? 0, stockMinimum: int.tryParse(v['minimum']!) ?? 0,
          producteur: v['producteur'] ?? '', origine: v['origine'] ?? '', preparation: v['preparation'] ?? '',
          categorie: v['categorie'], uniteGros: v['unite_gros'], contenance: int.tryParse(v['contenance']!) ?? 1,
          prixGros: int.tryParse(v['gros']!) ?? 0, prixAchatGros: int.tryParse(v['achat']!) ?? 0), succes: 'Produit enregistré.'));
}

class _Fournisseurs extends StatelessWidget {
  const _Fournisseurs();

  @override
  Widget build(BuildContext context) {
    final etat = Etat.de(context);
    final b = etat.base!;
    final s = etat.session!;
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (s.peut('achats', 'creer'))
        Wrap(spacing: 8, children: [
          FilledButton.icon(
            onPressed: () => formulaire(context, 'Nouveau fournisseur', const [
              Champ('nom', 'Nom'),
              Champ('contact', 'Téléphone, e-mail'),
              Champ('adresse', 'Adresse'),
            ], (c, v) => reussir(c, () => Stocks.creerFournisseur(s, nom: v['nom']!, contact: v['contact']!, adresse: v['adresse']!), succes: 'Fournisseur créé.')),
            icon: const Icon(Icons.add_business_outlined),
            label: const Text('Nouveau fournisseur'),
          ),
          OutlinedButton.icon(onPressed: () => _commande(context), icon: const Icon(Icons.description_outlined), label: const Text('Bon de commande')),
        ]),
      const SizedBox(height: 12),
      const TitreSection('Fournisseurs et dettes'),
      Card(
        child: Column(children: [
          for (final f in b.lignes('SELECT * FROM fournisseurs ORDER BY nom'))
            () {
              final du = -Moteur.solde(b, 'CS', '4011', tiers: f['id'] as String);
              return ListTile(
                title: Text(f['nom'] as String),
                subtitle: Text(f['contact'] as String),
                trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
                  Text('Dette ${fcfa(du)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  if (du > 0 && s.peut('achats', 'creer'))
                    TextButton(
                      onPressed: () => formulaire(context, 'Règlement de ${f['nom']}', [
                        Champ('montant', 'Montant (FCFA)', initial: '$du', nombre: true),
                        Champ('mode', 'Mode', choix: [for (final m in Modes.encaissables) (m, Modes.libelles[m]!)]),
                        const Champ('reference', 'Référence (chèque, virement, transaction)'),
                      ], (c, v) => reussir(c, () => Stocks.reglerFournisseur(s, fournisseur: f['id'] as String, montant: int.tryParse(v['montant']!) ?? 0,
                          mode: v['mode']!, reference: v['reference']!.isEmpty ? null : v['reference']), succes: 'Règlement enregistré.')),
                      child: const Text('Régler'),
                    ),
                ]),
              );
            }(),
        ]),
      ),
      const SizedBox(height: 12),
      const TitreSection('Commandes'),
      Card(
        child: Column(children: [
          for (final c in b.lignes('SELECT c.*, f.nom FROM commandes c JOIN fournisseurs f ON f.id=c.fournisseur ORDER BY c.date DESC LIMIT 50'))
            ListTile(
              title: Text('${c['piece']} · ${c['nom']}'),
              subtitle: Text('${dateFr(depuisIso(c['date'] as String))} · ${c['statut'] == 'recue' ? 'reçue' : c['statut'] == 'annulee' ? 'annulée' : 'envoyée'}'),
            ),
        ]),
      ),
    ]);
  }

  void _commande(BuildContext context) {
    final b = Etat.lire(context).base!;
    final fournisseurs = [for (final f in b.lignes('SELECT id, nom FROM fournisseurs ORDER BY nom')) (f['id'] as String, f['nom'] as String)];
    final produits = [for (final p in b.lignes('SELECT code, designation FROM produits WHERE actif=1 ORDER BY designation')) (p['code'] as String, p['designation'] as String)];
    if (fournisseurs.isEmpty || produits.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Créez d’abord un fournisseur et des produits.')));
      return;
    }
    formulaire(context, 'Bon de commande', [
      Champ('fournisseur', 'Fournisseur', choix: fournisseurs),
      Champ('produit', 'Produit', choix: produits),
      const Champ('quantite', 'Quantité', nombre: true),
      const Champ('prix', 'Prix unitaire prévu (FCFA)', nombre: true),
    ], (c, v) => reussir(c, () => Stocks.commander(Etat.lire(c).session!, fournisseur: v['fournisseur']!, lignes: [
          LigneStock(v['produit']!, int.tryParse(v['quantite']!) ?? 0, coutUnitaire: int.tryParse(v['prix']!) ?? 0)
        ]), succes: 'Bon de commande enregistré.'));
  }
}

class _Inventaire extends StatefulWidget {
  final String stock;
  const _Inventaire({super.key, required this.stock});
  @override
  State<_Inventaire> createState() => _InventaireState();
}

/// Inventaire par produit : quantité comptée en boîtes et en détail, prix
/// d'achat de la boîte, prix de vente en gros et au détail. Seules les lignes
/// modifiées sont enregistrées.
class _InventaireState extends State<_Inventaire> {
  final Map<String, Map<String, TextEditingController>> _c = {};
  String _filtre = '';
  String? _categorie;

  Map<String, TextEditingController> _ligne(Base b, Ligne p) => _c.putIfAbsent(p['code'] as String, () {
        final code = p['code'] as String;
        final contenance = (p['contenance'] as int?) ?? 1;
        final aStock = Stocks.lots(b, code).isNotEmpty;
        final q = aStock ? Stocks.quantite(b, code) : (Stocks.quantiteListe(p['designation'] as String, p['dosage'] as String) ?? 0);
        String v(int x) => x == 0 ? '' : '$x';
        return {
          'contenance': TextEditingController(text: '$contenance'),
          'boites': TextEditingController(text: contenance > 1 ? v(q ~/ contenance) : '$q'),
          'detail': TextEditingController(text: contenance > 1 ? v(q % contenance) : ''),
          'achat': TextEditingController(text: v((p['prix_achat_gros'] as int?) ?? 0)),
          'gros': TextEditingController(text: v((p['prix_gros'] as int?) ?? 0)),
          'vente': TextEditingController(text: v(p['prix_vente'] as int)),
        };
      });

  int _n(TextEditingController t) => int.tryParse(t.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  @override
  Widget build(BuildContext context) {
    final etat = Etat.de(context);
    final b = etat.base!;
    final s = etat.session!;
    final ok = s.peut('stocks', 'creer') && etat.estCentral;
    final tous = b.lignes('SELECT * FROM produits WHERE stock=? AND actif=1 ORDER BY categorie, designation', [widget.stock]);
    final categories = {for (final p in tous) p['categorie'] as String}..remove('');
    final produits = tous
        .where((p) => (_categorie == null || p['categorie'] == _categorie) && '${p['designation']} ${p['dosage']}'.toLowerCase().contains(_filtre.toLowerCase()))
        .toList();
    final etroit = MediaQuery.sizeOf(context).width < 700;
    Widget champ(TextEditingController c, String l, {double w = 92}) => SizedBox(
          width: w,
          child: TextField(controller: c, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: l, isDense: true)),
        );
    return ListView(padding: const EdgeInsets.all(16), children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (ok && widget.stock == 'PHM')
          OutlinedButton.icon(
            onPressed: () => executer(context, () => Stocks.importerListePharmacie(s), succes: 'Liste de la pharmacie chargée : vérifiez les quantités et les prix, puis enregistrez.'),
            icon: const Icon(Icons.playlist_add),
            label: const Text('Charger la liste de l’inventaire de la pharmacie'),
          ),
        OutlinedButton.icon(
          onPressed: () => afficherPdf(context, () => Documents.rapport(b, EtatsStocks.ficheComptage(b, widget.stock, dateIso(b.maintenant))), 'Fiche de comptage'),
          icon: const Icon(Icons.print_outlined),
          label: const Text('Fiche de comptage'),
        ),
        OutlinedButton.icon(
          onPressed: () => afficherPdf(context, () => Documents.rapport(b, EtatsStocks.inventaire(b, widget.stock)), 'Écarts d’inventaire'),
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: const Text('Écarts du dernier inventaire'),
        ),
      ]),
      const SizedBox(height: 12),
      const Text('Saisissez ce que vous comptez : nombre de boîtes pleines et unités de détail en plus (plaquettes, ampoules, suppositoires…). '
          'Les prix se mettent ici aussi. Seules les lignes modifiées sont enregistrées.'),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SizedBox(
          width: 260,
          child: TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Rechercher', isDense: true),
            onChanged: (v) => setState(() => _filtre = v),
          ),
        ),
        if (categories.isNotEmpty)
          SizedBox(
            width: 260,
            child: DropdownButtonFormField<String?>(
              initialValue: _categorie,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Catégorie', isDense: true),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('Toutes')),
                for (final c in categories) DropdownMenuItem<String?>(value: c, child: Text(c, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => _categorie = v),
            ),
          ),
      ]),
      const SizedBox(height: 8),
      if (produits.isEmpty) const EtatVide('Aucun produit.'),
      for (final p in produits)
        () {
          final c = _ligne(b, p);
          final contenance = _n(c['contenance']!) < 1 ? 1 : _n(c['contenance']!);
          final total = _n(c['boites']!) * contenance + _n(c['detail']!);
          return Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${p['designation']} ${p['dosage']}'.trim(), style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('${p['categorie']}${(p['categorie'] as String).isEmpty ? '' : ' · '}en stock : ${Stocks.enBoites(p, Stocks.quantite(b, p['code'] as String))}',
                    style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.end, children: [
                  champ(c['contenance']!, '${p['unite']}s / ${p['unite_gros']}', w: etroit ? 100 : 130),
                  champ(c['boites']!, '${p['unite_gros']}s'),
                  if (contenance > 1) champ(c['detail']!, '+ ${p['unite']}s'),
                  champ(c['achat']!, 'Achat ${p['unite_gros']}', w: 110),
                  if (contenance > 1) champ(c['gros']!, 'Vente ${p['unite_gros']}', w: 110),
                  champ(c['vente']!, 'Vente ${p['unite']}', w: 110),
                  Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('= $total ${p['unite']}${total > 1 ? 's' : ''}')),
                ]),
              ]),
            ),
          );
        }(),
      const SizedBox(height: 12),
      if (ok)
        FilledButton.icon(
          icon: const Icon(Icons.save_outlined),
          label: const Text('Enregistrer l’inventaire et les prix'),
          onPressed: () async {
            if (!await confirmer(context, 'Enregistrer les quantités comptées et les prix ? Les écarts sont enregistrés à la date d’aujourd’hui.') || !context.mounted) return;
            var n = 0;
            final fait = reussir(context, () {
              for (final p in tous) {
                final c = _c[p['code']];
                if (c == null) continue;
                final contenance = _n(c['contenance']!) < 1 ? 1 : _n(c['contenance']!);
                final achat = _n(c['achat']!), gros = _n(c['gros']!), vente = _n(c['vente']!);
                if (contenance != p['contenance'] || achat != p['prix_achat_gros'] || gros != p['prix_gros'] || vente != p['prix_vente']) {
                  Stocks.enregistrerProduit(s,
                      code: p['code'] as String,
                      designation: p['designation'] as String,
                      stock: widget.stock,
                      forme: p['forme'] as String,
                      dosage: p['dosage'] as String,
                      unite: p['unite'] as String,
                      prixVente: vente,
                      stockMinimum: p['stock_minimum'] as int,
                      producteur: p['producteur'] as String,
                      origine: p['origine'] as String,
                      preparation: p['preparation'] as String,
                      contenance: contenance,
                      prixGros: gros,
                      prixAchatGros: achat);
                  n++;
                }
                final total = _n(c['boites']!) * contenance + _n(c['detail']!);
                if (Stocks.fixerQuantite(s, produit: p['code'] as String, quantite: total, coutUnitaire: achat > 0 ? (achat / contenance).round() : null) != null) n++;
              }
            }, succes: 'Inventaire enregistré.');
            if (fait) {
              setState(_c.clear);
              if (n == 0 && context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Aucun changement.')));
            }
          },
        ),
    ]);
  }
}

/// Sortie de stock : vente, délivrance (séjour ou désintoxication), distribution, perte…
Future<void> ouvrirSortieStock(BuildContext context, {required String stock, String? type, String? sejour, String? dossier}) {
  final b = Etat.lire(context).base!;
  final produits = [
    for (final p in b.lignes('SELECT code, designation, prix_vente FROM produits WHERE stock=? AND actif=1 ORDER BY designation', [stock]))
      if (Stocks.quantite(b, p['code'] as String) > 0) (p['code'] as String, '${p['designation']} (${Stocks.quantite(b, p['code'] as String)} en stock, ${fcfa(p['prix_vente'] as int)})')
  ];
  if (produits.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Aucun produit en stock.')));
    return Future.value();
  }
  final types = type != null
      ? [(type, Stocks.typesSortie[type]!)]
      : [for (final e in Stocks.typesSortie.entries) if (!e.key.startsWith('delivrance') && (stock != 'LAB' || e.key != 'vente')) (e.key, e.value)];
  return formulaire(context, type == null ? 'Sortie de stock' : Stocks.typesSortie[type]!, [
    Champ('type', 'Nature de la sortie', choix: types, modifiable: type == null),
    Champ('produit', 'Produit', choix: produits),
    const Champ('quantite', 'Quantité', nombre: true),
    if (type == 'vente' || type == null) Champ('mode', 'Mode de paiement (vente)', choix: [for (final m in [...Modes.encaissables, Modes.credit]) (m, Modes.libelles[m]!)]),
    if (type == 'vente' || type == null) const Champ('reference', 'Référence mobile money (si MoMo)'),
    if (dossier != null || sejour != null)
      const Champ('facturer', 'Prise en charge', choix: [('oui', 'Facturé au patient'), ('non', 'Compris dans le forfait (non facturé)')]),
    if (type == null) const Champ('motif', 'Motif (pertes, casse, péremption)'),
    if (type == null) const Champ('beneficiaires', 'Bénéficiaires (distribution gratuite)'),
  ], (c, v) {
    final op = executer(
        c,
        () => Stocks.sortir(Etat.lire(c).session!,
            stock: stock,
            type: v['type']!,
            lignes: [LigneStock(v['produit']!, int.tryParse(v['quantite']!) ?? 0)],
            mode: v['mode'] ?? Modes.especes,
            reference: (v['reference'] ?? '').isEmpty ? null : v['reference'],
            sejour: sejour,
            dossierDesintox: dossier,
            facturer: v['facturer'] != 'non',
            motif: (v['motif'] ?? '').isEmpty ? null : v['motif'],
            beneficiaires: (v['beneficiaires'] ?? '').isEmpty ? null : v['beneficiaires']),
        succes: 'Sortie enregistrée.');
    if (op != null && (op.d<int>('total') > 0) && v['type'] == 'vente') {
      Future.microtask(() => context.mounted ? afficherRecu(context, op.uuid) : null);
    }
    return op != null;
  });
}

/// Entrée en stock : réception d'achat (lot, péremption, coût) ou don.
Future<void> ouvrirEntreeStock(BuildContext context, {required String stock}) {
  final b = Etat.lire(context).base!;
  final produits = [for (final p in b.lignes('SELECT code, designation FROM produits WHERE stock=? AND actif=1 ORDER BY designation', [stock])) (p['code'] as String, p['designation'] as String)];
  if (produits.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ajoutez d’abord des produits.')));
    return Future.value();
  }
  final fournisseurs = [for (final f in b.lignes('SELECT id, nom FROM fournisseurs ORDER BY nom')) (f['id'] as String, f['nom'] as String)];
  final donateurs = [for (final d in b.lignes('SELECT id, nom FROM donateurs ORDER BY nom')) (d['id'] as String, d['nom'] as String)];
  final commandes = [for (final c in b.lignes("SELECT uuid_op, piece FROM commandes WHERE statut='envoyee' ORDER BY date DESC")) (c['uuid_op'] as String, c['piece'] as String)];
  return formulaire(context, 'Entrée en stock', [
    const Champ('origine', 'Origine', choix: [
      ('achat', 'Achat'),
      ('production', 'Production de la structure (miel, remèdes…)'),
      ('initial', 'Stock de départ (ce qu’il y a déjà en magasin)'),
      ('don', 'Don en nature'),
      ('retour', 'Retour'),
    ]),
    Champ('fournisseur', 'Fournisseur (achat)', choix: [('', 'Fournisseur divers'), ...fournisseurs]),
    Champ('donateur', 'Donateur (don)', choix: [('', 'Aucun'), ...donateurs]),
    Champ('commande', 'Bon de commande reçu', choix: [('', 'Aucun'), ...commandes]),
    Champ('produit', 'Produit', choix: produits),
    const Champ('quantite', 'Quantité', nombre: true),
    const Champ('lot', 'Numéro de lot (facultatif)'),
    Champ('peremption', stock == 'PHM' ? 'Date de péremption (JJ/MM/AAAA)' : 'Date de péremption (JJ/MM/AAAA, facultatif)'),
    const Champ('cout', "Coût unitaire (prix d'achat ou coût de revient, FCFA)", nombre: true),
    const Champ('facture', 'N° de facture fournisseur'),
    Champ('paiement', 'Paiement (achat)', choix: [
      ('', 'À crédit : dette envers le fournisseur'),
      for (final m in [Modes.especes, Modes.orange, Modes.mtn, Modes.virement]) (m, 'Payé comptant : ${Modes.libelles[m]}'),
    ]),
  ], (c, v) => reussir(
      c,
      () => Stocks.entrer(Etat.lire(c).session!,
          stock: stock,
          origine: v['origine']!,
          fournisseur: v['fournisseur']!.isEmpty ? null : v['fournisseur'],
          donateur: v['donateur']!.isEmpty ? null : v['donateur'],
          commande: v['commande']!.isEmpty ? null : v['commande'],
          facture: v['facture'],
          payeComptant: v['paiement']!.isEmpty ? null : v['paiement'],
          lignes: [
            LigneStock(v['produit']!, int.tryParse(v['quantite']!) ?? 0,
                lot: v['lot'], peremption: v['peremption']!.isEmpty ? null : _iso(v['peremption']!), coutUnitaire: int.tryParse(v['cout']!) ?? 0)
          ]),
      succes: 'Entrée enregistrée.'));
}

String _iso(String fr) {
  if (!RegExp(r'^\d{1,2}/\d{1,2}/\d{4}$').hasMatch(fr)) throw const RegleMetier('Date de péremption : format JJ/MM/AAAA.');
  return isoDepuisFr(fr);
}

/// Pour l'écran d'accueil : la session a-t-elle accès aux stocks ?
bool accesStocks(Session s) => s.peut('stocks', 'voir');
