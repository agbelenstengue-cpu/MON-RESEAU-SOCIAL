/// Ventes de produits et services : miel, remèdes et autres produits
/// traditionnels (retirés du stock), massages et autres services ; relevé
/// des ventes du jour ou du mois ; produits et prix.
library;

import 'package:material_ui/material_ui.dart';

import '../../modules/depenses/accords.dart';
import '../../modules/parametrage/parametrage.dart';
import '../../modules/stocks/stocks.dart';
import '../../modules/tresorerie/tresorerie.dart';
import '../../modules/ventes/ventes.dart';
import '../../noyau/base.dart';
import '../../noyau/operations.dart';
import '../../noyau/outils.dart';
import '../../pdf/documents.dart';
import '../../rapports/etats_ventes.dart';
import '../../rapports/modele.dart';
import '../etat_app.dart';
import '../theme.dart';
import '../widgets/commun.dart';
import '../widgets/formulaire.dart';
import '../widgets/pdf_ui.dart';
import 'patients.dart';
import 'stocks_ecran.dart';

class EcranVentes extends StatelessWidget {
  const EcranVentes({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: Column(children: [
          Material(
            color: Theme.of(context).colorScheme.surface,
            child: const TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
              Tab(text: 'Nouvelle vente'),
              Tab(text: 'Ventes et relevés'),
              Tab(text: 'Produits, services et prix'),
            ]),
          ),
          const Expanded(child: TabBarView(children: [_NouvelleVente(), _VentesDuJour(), _Produits()])),
        ]),
      );
}

/// Un service qui porte le nom d'un produit en stock (ex. « Miel ») : vendu
/// ainsi, il ne diminue pas le stock.
String? _doublonProduit(Base b, String libelle) {
  final mots = libelle.toLowerCase();
  for (final p in b.lignes("SELECT designation FROM produits WHERE actif=1 AND stock IN ('PHT','PHM')")) {
    final d = (p['designation'] as String).toLowerCase().split(RegExp(r'[\s(]')).first;
    if (d.length >= 4 && mots.contains(d)) return p['designation'] as String;
  }
  return null;
}

class _Ligne {
  final String code;
  final bool service;
  final String libelle;
  final int prix;
  int quantite;

  /// Produit vendable en gros (boîte) et au détail.
  final int contenance;
  final int prixGros;
  final String uniteGros;
  final String unite;
  bool gros = false;
  _Ligne(this.code, this.service, this.libelle, this.prix, this.quantite,
      {this.contenance = 1, this.prixGros = 0, this.uniteGros = 'boîte', this.unite = ''});
  int get prixUnitaire => gros ? prixGros : prix;
}

class _NouvelleVente extends StatefulWidget {
  const _NouvelleVente();
  @override
  State<_NouvelleVente> createState() => _NouvelleVenteState();
}

class _NouvelleVenteState extends State<_NouvelleVente> {
  final List<_Ligne> _panier = [];
  final _client = TextEditingController();
  final _reference = TextEditingController();
  String? _patient;
  String _mode = Modes.especes;
  String _filtre = '';
  String? _ok; // nature de l'OK du responsable, null : vente normale
  final _okMontant = TextEditingController();
  final _okMotif = TextEditingController();
  String _okCategorie = 'externe';
  List<Operation>? _faites;

  void _ajouter(String code, bool service, String libelle, int prix, {Map<String, Object?>? produit}) => setState(() {
        final l = _panier.where((x) => x.code == code && x.service == service);
        if (l.isNotEmpty) {
          l.first.quantite++;
        } else {
          _panier.add(_Ligne(code, service, libelle, prix, 1,
              contenance: (produit?['contenance'] as int?) ?? 1,
              prixGros: (produit?['prix_gros'] as int?) ?? 0,
              uniteGros: (produit?['unite_gros'] as String?) ?? 'boîte',
              unite: (produit?['unite'] as String?) ?? ''));
        }
      });

  @override
  Widget build(BuildContext context) {
    final etat = Etat.de(context);
    final b = etat.base!;
    final s = etat.session!;
    if (_faites != null) return _confirmation(context);
    final jour = dateIso(b.maintenant);
    final q = _filtre.toLowerCase();
    final produits = [
      for (final p in b.lignes("SELECT * FROM produits WHERE actif=1 AND (stock='PHT' OR (stock='PHM' AND (prix_vente>0 OR prix_gros>0))) ORDER BY stock DESC, designation"))
        if ((p['designation'] as String).toLowerCase().contains(q)) p
    ];
    final services = [
      for (final a in b.lignes(
          "SELECT c.*, t.libelle AS service FROM actes_catalogue c JOIN activites t ON t.code=c.activite WHERE c.actif=1 AND c.activite<>'LAB' ORDER BY t.libelle, c.libelle"))
        if ((a['libelle'] as String).toLowerCase().contains(q) || (a['service'] as String).toLowerCase().contains(q)) a
    ];
    int prixActe(String code) {
      try {
        return Parametrage.tarif(b, code, jour);
      } on RegleMetier {
        return 0;
      }
    }

    final normal = _panier.fold<int>(0, (t, l) => t + l.prixUnitaire * l.quantite);
    final total = switch (_ok) {
      'gratuit' => 0,
      'moitie' => (normal / 2).round(),
      'montant' => lireMontant(_okMontant),
      _ => normal,
    };
    final patient = _patient == null ? null : b.ligne('SELECT * FROM patients WHERE id=?', [_patient]);
    final etroit = MediaQuery.sizeOf(context).width < 600;
    Widget tuile(String titre, String detail, VoidCallback f, {bool alerte = false}) => SizedBox(
          width: etroit ? double.infinity : 210,
          child: Carte(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            onTap: f,
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titre, style: const TextStyle(fontWeight: FontWeight.w600), maxLines: 2, overflow: TextOverflow.ellipsis),
                  Text(detail, style: TextStyle(fontSize: 12, color: alerte ? Couleurs.baisse : Theme.of(context).hintColor)),
                ]),
              ),
              const Icon(Icons.add_circle_outline, color: Couleurs.primaire),
            ]),
          ),
        );
    return Column(children: [
      Expanded(
        child: PageContenu(largeurMax: 980, enfants: [
          TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Rechercher un produit ou un service (miel, massage…)'),
            onChanged: (v) => setState(() => _filtre = v),
          ),
          const SizedBox(height: 12),
          if (produits.isNotEmpty) ...[
            const Text('Produits', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final p in produits)
                () {
                  final dispo = Stocks.quantite(b, p['code'] as String);
                  final c = (p['contenance'] as int?) ?? 1;
                  if ((p['prix_vente'] as int) <= 0 && (p['prix_gros'] as int? ?? 0) <= 0) {
                    return tuile('${p['designation']} ${p['dosage']}'.trim(), 'Prix à fixer · stock ${Stocks.enBoites(p, dispo)}', () => _fixerPrix(context, p),
                        alerte: true);
                  }
                  return tuile('${p['designation']} ${p['dosage']}'.trim(),
                      '${fcfa(p['prix_vente'] as int)} le ${p['unite']}${c > 1 && (p['prix_gros'] as int) > 0 ? ' · ${fcfa(p['prix_gros'] as int)} la ${p['unite_gros']}' : ''} · stock ${Stocks.enBoites(p, dispo)}',
                      () => _ajouter(p['code'] as String, false, '${p['designation']} ${p['dosage']}'.trim(), p['prix_vente'] as int, produit: p),
                      alerte: dispo <= 0);
                }(),
            ]),
            const SizedBox(height: 14),
          ],
          if (produits.isEmpty && _filtre.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text('Aucun produit en vente : fixez un prix dans l’onglet « Produits, prix et stock » (par exemple le miel).'),
            ),
          const Text('Services', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final a in services)
              tuile(a['libelle'] as String,
                  _doublonProduit(b, a['libelle'] as String) != null
                      ? 'Attention : vendu comme service, le stock ne diminue pas. Vendez plutôt le produit « ${_doublonProduit(b, a['libelle'] as String)} ».'
                      : '${a['service']} · ${fcfa(prixActe(a['code'] as String))}',
                  () => _ajouter(a['code'] as String, true, a['libelle'] as String, prixActe(a['code'] as String))),
          ]),
          const SizedBox(height: 18),
          if (_panier.isNotEmpty) ...[
            const TitreSection('Vente en cours'),
            Card(
              child: Column(children: [
                for (final l in _panier)
                  ListTile(
                    dense: true,
                    title: Text(l.libelle),
                    subtitle: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Text('${fcfa(l.prixUnitaire)} × ${l.quantite} ${l.service ? '' : (l.gros ? l.uniteGros : l.unite)}'),
                      if (!l.service && l.contenance > 1 && l.prixGros > 0)
                        ChoixPastilles<bool>(
                          options: [(false, 'Au détail (${l.unite})'), (true, 'En gros (${l.uniteGros} de ${l.contenance})')],
                          valeur: l.gros,
                          onChanged: (v) => setState(() => l.gros = v),
                        ),
                    ]),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                          icon: const Icon(Icons.remove),
                          onPressed: () => setState(() => l.quantite > 1 ? l.quantite-- : _panier.remove(l))),
                      Text('${l.quantite}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      IconButton(icon: const Icon(Icons.add), onPressed: () => setState(() => l.quantite++)),
                      SizedBox(width: 96, child: Text(fcfa(l.prixUnitaire * l.quantite), textAlign: TextAlign.right)),
                    ]),
                  ),
              ]),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: patient != null
                    ? Text('Patient : ${patient['nom']} ${patient['prenoms']}', style: const TextStyle(fontWeight: FontWeight.w600))
                    : TextField(
                        controller: _client,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(labelText: 'Client (facultatif)', hintText: 'Laisser vide : « Client divers »')),
              ),
              TextButton(
                onPressed: () async {
                  if (_patient != null) return setState(() => _patient = null);
                  final id = await choisirPatient(context);
                  if (id != null) setState(() => _patient = id);
                },
                child: Text(_patient == null ? 'Patient enregistré' : 'Retirer'),
              ),
            ]),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _ok != null,
              onChanged: (v) => setState(() => _ok = v ? 'moitie' : null),
              title: const Text('Vente avec un OK du responsable'),
              subtitle: const Text('Gratuite, à moitié, à un montant convenu ou sans paiement préalable : le produit sort quand même du stock.'),
            ),
            if (_ok != null) ...[
              ChoixPastilles<String>(
                options: [for (final e in Accords.natures.entries) (e.key, e.value)],
                valeur: _ok!,
                onChanged: (v) => setState(() => _ok = v),
              ),
              const SizedBox(height: 8),
              ChoixPastilles<String>(
                options: const [('externe', 'Patient externe'), ('interne', 'Patient interne')],
                valeur: _okCategorie,
                onChanged: (v) => setState(() => _okCategorie = v),
              ),
              if (_ok == 'montant') ...[
                const SizedBox(height: 8),
                ChampMontant(controleur: _okMontant, libelle: 'Montant convenu pour l’ensemble (FCFA)', onChanged: (_) => setState(() {})),
              ],
              if (_ok == 'sans_paiement' && _patient == null)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('Choisissez le patient enregistré (bouton ci-dessus) : ce qu’il doit sera suivi.', style: TextStyle(color: Couleurs.stable)),
                ),
              const SizedBox(height: 8),
              TextField(controller: _okMotif, decoration: const InputDecoration(labelText: 'Motif de l’OK (obligatoire)')),
              const SizedBox(height: 8),
            ],
            if (_ok != 'gratuit' && _ok != 'sans_paiement')
              ChoixPastilles<String>(
                options: [
                  for (final m in [Modes.especes, Modes.orange, Modes.mtn, Modes.virement, if (_patient != null) Modes.credit]) (m, Modes.libelles[m]!)
                ],
                valeur: _mode,
                onChanged: (v) => setState(() => _mode = v),
              ),
            if (_mode != Modes.especes && _mode != Modes.credit) ...[
              const SizedBox(height: 8),
              TextField(controller: _reference, decoration: const InputDecoration(labelText: 'Référence de la transaction')),
            ],
          ],
        ]),
      ),
      Material(
        elevation: 8,
        color: Theme.of(context).colorScheme.surface,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Flex(
              direction: etroit ? Axis.vertical : Axis.horizontal,
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: etroit ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
              children: [
                Flexible(fit: FlexFit.loose, child: Text('Total : ${fcfa(total)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
                const SizedBox(width: 12, height: 8),
                FilledButton.icon(
                  onPressed: _panier.isEmpty
                      ? null
                      : () {
                          final ops = executer(
                              context,
                              () => Ventes.vendre(s,
                                  articles: [for (final l in _panier) ArticleVente(l.code, service: l.service, quantite: l.quantite, prix: l.service ? null : l.prixUnitaire, gros: l.gros)],
                                  mode: _mode,
                                  reference: _reference.text.trim().isEmpty ? null : _reference.text.trim(),
                                  patient: _patient,
                                  client: _client.text,
                                  okNature: _ok,
                                  okMontant: lireMontant(_okMontant),
                                  okMotif: _okMotif.text,
                                  okCategorie: _okCategorie),
                              succes: _ok == null ? 'Vente enregistrée.' : 'Vente enregistrée avec l’OK (noté dans le cahier des OK).');
                          if (ops != null) setState(() => _faites = ops);
                        },
                  icon: const Icon(Icons.check),
                  label: Text(_ok == 'gratuit' || _ok == 'sans_paiement' || _mode == Modes.credit ? 'Enregistrer' : 'Encaisser'),
                ),
              ],
            ),
          ),
        ),
      ),
    ]);
  }

  void _fixerPrix(BuildContext context, Map<String, Object?> p) {
    final s = Etat.lire(context).session!;
    formulaire(context, 'Prix de vente : ${p['designation']}', [
      Champ('prix', 'Prix par ${p['unite']} (FCFA)', nombre: true),
    ], (c, v) => reussir(
        c,
        () => p['remede'] == 1
            ? Stocks.prixLitre(s, p['code'] as String, int.tryParse(v['prix']!) ?? 0)
            : Stocks.enregistrerProduit(s,
                code: p['code'] as String,
                designation: p['designation'] as String,
                stock: p['stock'] as String,
                forme: p['forme'] as String,
                dosage: p['dosage'] as String,
                unite: p['unite'] as String,
                prixVente: int.tryParse(v['prix']!) ?? 0,
                stockMinimum: p['stock_minimum'] as int,
                producteur: p['producteur'] as String,
                origine: p['origine'] as String,
                preparation: p['preparation'] as String),
        succes: 'Prix enregistré : touchez de nouveau le produit pour le vendre.'));
  }

  Widget _confirmation(BuildContext context) => PageContenu(largeurMax: 520, enfants: [
        const SizedBox(height: 24),
        const CircleAvatar(radius: 34, backgroundColor: Color(0xFFE3F4E8), child: Icon(Icons.check, size: 38, color: Couleurs.hausse)),
        const SizedBox(height: 14),
        const Text('Vente enregistrée', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        const Text('Le stock est diminué et l’argent est ajouté à la trésorerie.', textAlign: TextAlign.center),
        const SizedBox(height: 16),
        for (final op in _faites!)
          Card(
            child: ListTile(
              leading: const Icon(Icons.receipt_long),
              title: Text(op.piece ?? ''),
              subtitle: Text(fcfa(op.d<int?>('total') ?? 0)),
              trailing: const Text('Reçu'),
              onTap: () => afficherRecu(context, op.uuid),
            ),
          ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () => setState(() {
            _faites = null;
            _ok = null;
            _okMontant.clear();
            _okMotif.clear();
            _panier.clear();
            _client.clear();
            _reference.clear();
            _patient = null;
          }),
          child: const Text('Nouvelle vente'),
        ),
      ]);
}

class _VentesDuJour extends StatefulWidget {
  const _VentesDuJour();
  @override
  State<_VentesDuJour> createState() => _VentesDuJourState();
}

class _VentesDuJourState extends State<_VentesDuJour> {
  DateTime? _jour;
  bool _mois = false;

  @override
  Widget build(BuildContext context) {
    final b = Etat.de(context).base!;
    final jour = _jour ?? b.maintenant;
    final periode = _mois ? Periode.mois(dateIso(jour)) : Periode.jour(dateIso(jour));
    final r = EtatsVentes.releve(b, periode);
    final detail = r.sections.first.lignes;
    return PageContenu(enfants: [
      Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
        ChoixPastilles<bool>(options: const [(false, 'Jour'), (true, 'Mois')], valeur: _mois, onChanged: (v) => setState(() => _mois = v)),
        OutlinedButton.icon(
          icon: const Icon(Icons.event),
          label: Text(_mois ? 'Mois de ${dateFr(jour).substring(3)}' : dateFr(jour)),
          onPressed: () async {
            final d = await showDatePicker(context: context, initialDate: jour, firstDate: DateTime(2020), lastDate: b.maintenant);
            if (d != null) setState(() => _jour = d);
          },
        ),
        FilledButton.icon(
          onPressed: () => afficherPdf(context, () => Documents.rapport(b, r), r.nomFichier),
          icon: const Icon(Icons.visibility_outlined),
          label: const Text('Relevé des ventes (PDF)'),
        ),
      ]),
      const SizedBox(height: 12),
      Text('${r.synthese[0].$2} vente(s) · total ${r.synthese[1].$2}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
      const SizedBox(height: 8),
      if (detail.isEmpty)
        const EtatVide('Aucune vente sur la période.', icone: Icons.point_of_sale_outlined)
      else
        Card(
          child: Column(children: [
            for (final l in detail.reversed)
              ListTile(
                dense: true,
                title: Text('${l[3]} × ${l[4]}'),
                subtitle: Text('${l[0]} · ${l[1]} · ${l[2]} · ${l[7]}'),
                trailing: Text(fcfa(l[6] as int), style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
          ]),
        ),
    ]);
  }
}

/// Produits vendus (miel, remèdes, produits traditionnels…) : prix, stock,
/// entrée en stock et fiche de stock.
class _Produits extends StatelessWidget {
  const _Produits();

  @override
  Widget build(BuildContext context) {
    final etat = Etat.de(context);
    final b = etat.base!;
    final s = etat.session!;
    final ok = s.peut('stocks', 'creer') && etat.estCentral;
    final produits = b.lignes("SELECT * FROM produits WHERE actif=1 AND stock='PHT' ORDER BY designation");
    return PageContenu(largeurMax: 900, enfants: [
      Wrap(spacing: 10, runSpacing: 10, children: [
        if (ok)
          FilledButton.icon(
            onPressed: () => formulaire(context, 'Nouveau produit traditionnel', const [
              Champ('designation', 'Nom du produit (ex. Miel, Tisane…)'),
              Champ('unite', 'Unité de vente (bouteille, litre, sachet, pot…)', initial: 'bouteille'),
              Champ('prix', 'Prix de vente (FCFA)', nombre: true),
              Champ('minimum', 'Alerte quand le stock descend sous', nombre: true, initial: '5'),
            ], (c, v) => reussir(c, () {
              final base = v['designation']!.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
              final racine = 'PT-${base.isEmpty ? 'PROD' : base.substring(0, base.length < 10 ? base.length : 10)}';
              var code = racine;
              for (var i = 2; b.valeur('SELECT 1 FROM produits WHERE code=?', [code]) != null; i++) {
                code = '$racine$i';
              }
              Stocks.enregistrerProduit(s,
                  code: code, designation: v['designation']!, stock: 'PHT', unite: v['unite']!, prixVente: int.tryParse(v['prix']!) ?? 0,
                  stockMinimum: int.tryParse(v['minimum']!) ?? 0);
            }, succes: 'Produit ajouté.')),
            icon: const Icon(Icons.add),
            label: const Text('Ajouter un produit'),
          ),
        if (ok)
          FilledButton.tonalIcon(onPressed: () => _nouveauService(context), icon: const Icon(Icons.room_service_outlined), label: const Text('Ajouter un service')),
        if (s.peut('stocks', 'creer'))
          OutlinedButton.icon(onPressed: () => ouvrirEntreeStock(context, stock: 'PHT'), icon: const Icon(Icons.input), label: const Text('Entrée en stock')),
        OutlinedButton.icon(
          onPressed: () {
            final p = Periode.mois(dateIso(b.maintenant));
            afficherPdf(context, () => Documents.rapport(b, EtatsVentes.ficheStock(b, 'PHT', p)), 'Fiche de stock');
          },
          icon: const Icon(Icons.inventory_outlined),
          label: const Text('Fiche de stock du mois'),
        ),
      ]),
      const SizedBox(height: 12),
      Card(
        child: Column(children: [
          for (final p in produits)
            ListTile(
              title: Text(p['designation'] as String),
              subtitle: Text('Stock : ${Stocks.quantite(b, p['code'] as String)} ${p['unite']}${p['remede'] == 1 ? ' · remède (désintoxication)' : ''}'),
              trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                TextButton(
                  onPressed: !ok
                      ? null
                      : () => formulaire(context, 'Produit : ${p['designation']}', [
                            Champ('designation', 'Nom du produit', initial: p['designation'] as String, modifiable: p['remede'] != 1),
                            Champ('prix', 'Prix de vente par ${p['unite']} (FCFA)', nombre: true, initial: '${p['prix_vente']}'),
                          ], (c, v) => reussir(
                              c,
                              () => p['remede'] == 1
                                  ? Stocks.prixLitre(s, p['code'] as String, int.tryParse(v['prix']!) ?? 0)
                                  : Stocks.enregistrerProduit(s,
                                      code: p['code'] as String,
                                      designation: v['designation']!,
                                      stock: 'PHT',
                                      forme: p['forme'] as String,
                                      dosage: p['dosage'] as String,
                                      unite: p['unite'] as String,
                                      prixVente: int.tryParse(v['prix']!) ?? 0,
                                      stockMinimum: p['stock_minimum'] as int,
                                      producteur: p['producteur'] as String,
                                      origine: p['origine'] as String,
                                      preparation: p['preparation'] as String),
                              succes: 'Prix enregistré.')),
                  child: Text(fcfa(p['prix_vente'] as int)),
                ),
                IconButton(
                  tooltip: 'Fiche de stock',
                  icon: const Icon(Icons.description_outlined),
                  onPressed: () => afficherPdf(
                      context,
                      () => Documents.rapport(b, EtatsVentes.ficheStock(b, null, Periode('2000-01-01', dateIso(b.maintenant)), produit: p['code'] as String)),
                      'Fiche de stock ${p['designation']}'),
                ),
              ]),
            ),
        ]),
      ),
      const SizedBox(height: 20),
      const TitreSection('Services vendus', sousTitre: 'Touchez le prix pour le changer ; le crayon pour renommer.'),
      const SizedBox(height: 8),
      Card(
        child: Column(children: [
          for (final a in b.lignes(
              "SELECT c.*, t.libelle AS service FROM actes_catalogue c JOIN activites t ON t.code=c.activite WHERE c.actif=1 AND c.activite<>'LAB' ORDER BY t.libelle, c.libelle"))
            ListTile(
              dense: true,
              title: Text(a['libelle'] as String),
              subtitle: Text(a['service'] as String),
              trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                TextButton(
                  onPressed: !ok
                      ? null
                      : () => formulaire(context, 'Prix : ${a['libelle']}', [
                            Champ('prix', 'Prix (FCFA), à partir d’aujourd’hui', nombre: true, initial: '${_prix(b, a['code'] as String)}'),
                          ], (c, v) => reussir(c, () => Parametrage.definirTarif(s, a['code'] as String, int.tryParse(v['prix']!) ?? -1), succes: 'Prix enregistré.')),
                  child: Text(fcfa(_prix(b, a['code'] as String))),
                ),
                if (ok)
                  IconButton(
                    tooltip: 'Renommer',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => formulaire(context, 'Renommer', [Champ('libelle', 'Nom du service', initial: a['libelle'] as String)],
                        (c, v) => reussir(c, () => Parametrage.modifierActe(s, a['code'] as String, libelle: v['libelle']!, compteProduit: a['compte_produit'] as String),
                            succes: 'Service renommé.')),
                  ),
                if (ok)
                  IconButton(
                    tooltip: 'Retirer',
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: () async {
                      if (await confirmer(context, 'Retirer « ${a['libelle']} » de la vente ?') && context.mounted) {
                        executer(context, () => Parametrage.retirerActe(s, a['code'] as String), succes: 'Service retiré.');
                      }
                    },
                  ),
              ]),
            ),
        ]),
      ),
      const SizedBox(height: 8),
      Text('Les médicaments de la pharmacie moderne se gèrent dans « Pharmacies et stocks ».', style: TextStyle(color: Theme.of(context).hintColor)),
    ]);
  }

  static int _prix(Base b, String code) {
    try {
      return Parametrage.tarif(b, code, dateIso(b.maintenant));
    } on RegleMetier {
      return 0;
    }
  }

  /// Nouveau service vendu : rangé dans un service existant (massages,
  /// consultations…) ou dans un nouveau service créé ici.
  void _nouveauService(BuildContext context) {
    final etat = Etat.lire(context);
    final b = etat.base!;
    final s = etat.session!;
    final services = b.lignes("SELECT code, libelle, entite FROM activites WHERE actif=1 AND service=1 AND code<>'LAB' ORDER BY libelle");
    formulaire(context, 'Nouveau service vendu', [
      const Champ('libelle', 'Nom (ex. Massage relaxant 45 minutes)'),
      const Champ('prix', 'Prix (FCFA)', nombre: true),
      Champ('activite', 'Rangé dans', choix: [
        for (final a in services) (a['code'] as String, a['libelle'] as String),
        ('_nouveau', 'Un nouveau service (nom ci-dessous)'),
      ]),
      const Champ('nouveau', 'Nom du nouveau service (si « nouveau »)'),
    ], (c, v) => reussir(c, () {
      String slug(String t, int n) {
        final x = t.toUpperCase()
            .replaceAll(RegExp('[ÀÂÄ]'), 'A')
            .replaceAll(RegExp('[ÉÈÊË]'), 'E')
            .replaceAll(RegExp('[ÎÏ]'), 'I')
            .replaceAll(RegExp('[ÔÖ]'), 'O')
            .replaceAll(RegExp('[ÙÛÜ]'), 'U')
            .replaceAll(RegExp('[^A-Z0-9]'), '');
        return x.isEmpty ? 'SERV' : x.substring(0, x.length < n ? x.length : n);
      }

      final doublon = _doublonProduit(b, v['libelle']!);
      if (doublon != null) {
        throw RegleMetier('« $doublon » est un produit en stock : vendez-le comme produit (son prix se fixe ci-dessus), sinon le stock ne diminue pas.');
      }
      var activite = v['activite']!;
      if (activite == '_nouveau') {
        final nom = v['nouveau']!.trim();
        if (nom.isEmpty) throw const RegleMetier('Indiquez le nom du nouveau service.');
        var code = slug(nom, 8);
        if (!RegExp('^[A-Z]').hasMatch(code)) code = 'S$code';
        for (var i = 2; b.valeur('SELECT 1 FROM activites WHERE code=?', [code]) != null; i++) {
          code = '${slug(nom, 6)}$i';
        }
        Parametrage.ajouterActivite(s, code: code, libelle: nom, entite: 'CS');
        activite = code;
      }
      final compte = b.valeur('SELECT compte_produit FROM actes_catalogue WHERE activite=? LIMIT 1', [activite]) as String? ??
          (b.valeur("SELECT 1 FROM comptes WHERE entite='CS' AND numero='7065' AND actif=1") != null ? '7065' : '7061');
      final racine = '$activite-${slug(v['libelle']!, 8)}';
      var code = racine.length > 20 ? racine.substring(0, 20) : racine;
      for (var i = 2; b.valeur('SELECT 1 FROM actes_catalogue WHERE code=?', [code]) != null; i++) {
        code = '${racine.substring(0, racine.length > 17 ? 17 : racine.length)}$i';
      }
      Parametrage.ajouterActe(s, code: code, libelle: v['libelle']!, activite: activite, compteProduit: compte, prix: int.tryParse(v['prix']!) ?? 0);
    }, succes: 'Service ajouté : il apparaît dans « Nouvelle vente ».'));
  }
}
