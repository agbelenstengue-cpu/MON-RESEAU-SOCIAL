/// Personnel et paie ; immobilisations.
library;

import 'package:material_ui/material_ui.dart';

import '../../modules/immobilisations/immobilisations.dart';
import '../../modules/paie/paie.dart';
import '../../modules/tresorerie/tresorerie.dart';
import '../../noyau/base.dart';
import '../../noyau/outils.dart';
import '../../noyau/session.dart';
import '../../pdf/documents.dart';
import '../../rapports/etats_phase3.dart';
import '../../rapports/modele.dart';
import '../etat_app.dart';
import '../widgets/commun.dart';
import '../widgets/formulaire.dart';
import '../widgets/pdf_ui.dart';

const _entites = [('CS', 'Medical Center'), ('ONG', 'ONG')];

class EcranPaie extends StatefulWidget {
  const EcranPaie({super.key});
  @override
  State<EcranPaie> createState() => _EcranPaieState();
}

class _EcranPaieState extends State<EcranPaie> {
  String _entite = 'CS';
  late String _periode;

  @override
  void initState() {
    super.initState();
    _periode = dateIso(Etat.lire(context).base!.maintenant).substring(0, 7);
  }

  static const _mois = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
  String get _libMois => '${_mois[int.parse(_periode.substring(5)) - 1]} ${_periode.substring(0, 4)}';

  bool _calculee(Base b) =>
      b.valeur('SELECT 1 FROM bulletins b JOIN employes e ON e.id=b.employe WHERE e.entite=? AND b.periode=? AND b.annule=0', [_entite, _periode]) != null;

  @override
  Widget build(BuildContext context) {
    final etat = Etat.de(context);
    final b = etat.base!;
    final s = etat.session!;
    final ok = s.peut('paie', 'creer') && etat.estCentral;
    final etatSal = EtatsPaie.etatSalaires(b, _entite, _periode);
    final lignes = etatSal.sections.first.lignes;
    final total = etatSal.sections.first.ligneTotal!;
    final calculee = _calculee(b);
    final restant = calculee ? totauxPaie(b, _entite, _periode)['reste_a_payer']! : 0;
    final responsable = b.ligne('SELECT * FROM employes WHERE entite=? AND responsable=1 AND actif=1', [_entite]);
    final large = MediaQuery.sizeOf(context).width >= 900;
    return PageContenu(enfants: [
      Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
        ChoixPastilles<String>(
            options: const [('CS', 'Medical Center'), ('ONG', 'ONG')], valeur: _entite, onChanged: (v) => setState(() => _entite = v)),
        OutlinedButton.icon(
          icon: const Icon(Icons.event),
          label: Text('Mois : $_libMois'),
          onPressed: () async {
            final d = await showDatePicker(context: context, initialDate: depuisIso('$_periode-01'), firstDate: DateTime(2020), lastDate: DateTime(2100));
            if (d != null) setState(() => _periode = dateIso(d).substring(0, 7));
          },
        ),
      ]),
      const SizedBox(height: 12),
      if (responsable != null)
        Text('${_entite == 'CS' ? 'Responsable du Medical Center' : 'Responsable de l’ONG'} : ${responsable['nom']}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
      const SizedBox(height: 8),
      Carte(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Paie de $_libMois', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 6),
          Text(calculee
              ? 'Total des salaires ${fcfa(total[2] as int)} · net payable ${fcfa(total[5] as int)} · reste à payer ${fcfa(restant)}'
              : 'Paie non encore calculée. Montants prévus : salaires ${fcfa(total[2] as int)}, à verser ${fcfa(total[10] as int)}.'),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (ok && !calculee) FilledButton.icon(onPressed: () => _calculer(context), icon: const Icon(Icons.calculate_outlined), label: const Text('Calculer la paie du mois')),
            if (ok && calculee && restant > 0)
              FilledButton.icon(onPressed: () => _payer(context), icon: const Icon(Icons.payments_outlined), label: const Text('Payer les salaires')),
            OutlinedButton.icon(
              onPressed: () => afficherPdf(context, () => Documents.rapport(b, EtatsPaie.etatSalaires(b, _entite, _periode)), etatSal.nomFichier),
              icon: const Icon(Icons.table_chart_outlined),
              label: const Text('État des salaires (PDF)'),
            ),
            if (calculee)
              OutlinedButton(
                onPressed: () => afficherPdf(context, () => Documents.rapport(b, EtatsPaie.livre(b, _entite, Periode.mois('$_periode-01'))), 'Livre de paie'),
                child: const Text('Livre de paie'),
              ),
            if (ok && calculee)
              TextButton.icon(
                onPressed: () async {
                  if (await confirmer(context, 'Annuler la paie de $_libMois pour la refaire ? (Impossible si un salaire est déjà payé.)') && context.mounted) {
                    executer(context, () => Paie.annulerPaie(s, entite: _entite, periode: _periode), succes: 'Paie annulée : vous pouvez la recalculer.');
                  }
                },
                icon: const Icon(Icons.undo),
                label: const Text('Annuler et refaire'),
              ),
          ]),
        ]),
      ),
      const SizedBox(height: 16),
      Row(children: [
        const Expanded(child: TitreSection('Personnel')),
        if (ok) FilledButton.icon(onPressed: () => _employe(context, null), icon: const Icon(Icons.person_add_alt), label: const Text('Ajouter un salarié')),
      ]),
      const SizedBox(height: 8),
      if (lignes.isEmpty) const EtatVide('Aucun salarié.'),
      if (large && lignes.isNotEmpty)
        Card(
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              showCheckboxColumn: false,
              headingRowHeight: 44,
              dataRowMinHeight: 36,
              dataRowMaxHeight: 44,
              columnSpacing: 18,
              columns: const [
                DataColumn(label: Text('Matricule')),
                DataColumn(label: Text('Nom')),
                DataColumn(label: Text('Salaire'), numeric: true),
                DataColumn(label: Text('Avance'), numeric: true),
                DataColumn(label: Text('Sanction'), numeric: true),
                DataColumn(label: Text('Net payable'), numeric: true),
                DataColumn(label: Text('Dette'), numeric: true),
                DataColumn(label: Text('Retenue'), numeric: true),
                DataColumn(label: Text('Reste dette'), numeric: true),
                DataColumn(label: Text('À verser'), numeric: true),
                DataColumn(label: Text('')),
              ],
              rows: [
                for (final l in lignes)
                  DataRow(
                    onSelectChanged: ok ? (_) => _actionsSalarie(context, l[0] as String) : null,
                    cells: [
                      DataCell(Text('${l[0]}')),
                      DataCell(Text('${l[1]}', style: const TextStyle(fontWeight: FontWeight.w600))),
                      for (final i in [2, 3, 4, 5, 7, 8, 9, 10]) DataCell(Text(l[i] == null ? '' : montantCourt(l[i] as int))),
                      DataCell(Text('${l[11]}')),
                    ],
                  ),
                DataRow(cells: [
                  const DataCell(Text('')),
                  const DataCell(Text('TOTAL', style: TextStyle(fontWeight: FontWeight.bold))),
                  for (final i in [2, 3, 4, 5, 7, 8, 9, 10])
                    DataCell(Text(total[i] == null ? '' : montantCourt(total[i] as int), style: const TextStyle(fontWeight: FontWeight.bold))),
                  const DataCell(Text('')),
                ]),
              ],
            ),
          ),
        )
      else
        Card(
          child: Column(children: [
            for (final l in lignes)
              ListTile(
                title: Text('${l[1]}', style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${l[0]} · salaire ${fcfa(l[2] as int)}${l[7] != null ? ' · dette ${fcfa(l[7] as int)}' : ''}'
                    '${l[3] != null ? ' · avance ${fcfa(l[3] as int)}' : ''}${l[4] != null ? ' · sanction ${fcfa(l[4] as int)}' : ''}'),
                trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(fcfa(l[10] as int), style: const TextStyle(fontWeight: FontWeight.w700)),
                  if ('${l[11]}'.isNotEmpty) Text('${l[11]}', style: const TextStyle(fontSize: 12)),
                ]),
                onTap: ok ? () => _actionsSalarie(context, l[0] as String) : null,
              ),
          ]),
        ),
      const SizedBox(height: 8),
      Text('Touchez un salarié pour modifier sa fiche, enregistrer une avance ou une dette, voir son bulletin.', style: TextStyle(color: Theme.of(context).hintColor)),
      const SizedBox(height: 24),
      _Rubriques(periode: _periode, ok: ok),
    ]);
  }

  void _actionsSalarie(BuildContext context, String matricule) {
    final etat = Etat.lire(context);
    final b = etat.base!;
    final s = etat.session!;
    final e = b.ligne('SELECT * FROM employes WHERE matricule=?', [matricule])!;
    final id = e['id'] as String;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(title: Text('${e['nom']}', style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text('$matricule · ${e['poste']}')),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Modifier la fiche (nom, salaire, entité, CNI…)'),
              onTap: () {
                Navigator.pop(c);
                _employe(context, e);
              },
            ),
            ListTile(
              leading: const Icon(Icons.payments_outlined),
              title: const Text('Avance sur salaire'),
              subtitle: const Text('Déduite entièrement à la prochaine paie'),
              onTap: () {
                Navigator.pop(c);
                formulaire(context, 'Avance à ${e['nom']}', [
                  const Champ('montant', 'Montant (FCFA)', nombre: true),
                  Champ('mode', 'Payée par', choix: [for (final m in Modes.encaissables) (m, Modes.libelles[m]!)]),
                ], (d, v) => reussir(d, () => Paie.avance(s, employe: id, montant: int.tryParse(v['montant']!) ?? 0, mode: v['mode']!),
                    succes: 'Avance enregistrée.'));
              },
            ),
            for (final a in b.lignes(
                "SELECT o.uuid, o.piece, o.date_op, o.type, json_extract(o.donnees,'\$.montant') AS montant FROM operations o "
                "WHERE o.type IN ('avance_salaire','pret_employe') AND json_extract(o.donnees,'\$.employe')=? "
                'AND o.uuid NOT IN (SELECT uuid_annule FROM annulations) ORDER BY o.seq DESC LIMIT 6',
                [id]))
              ListTile(
                dense: true,
                leading: const Icon(Icons.history),
                title: Text('${a['type'] == 'avance_salaire' ? 'Avance' : 'Dette'} de ${fcfa(a['montant'] as int)} du ${dateFr(depuisIso(a['date_op'] as String))}'),
                subtitle: Text('${a['piece'] ?? ''}'),
                trailing: TextButton(
                  onPressed: () async {
                    Navigator.pop(c);
                    await annulerOperation(context, a['uuid'] as String);
                  },
                  child: const Text('Annuler'),
                ),
              ),
            ListTile(
              leading: const Icon(Icons.account_balance_outlined),
              title: const Text('Prêt ou dette envers la structure'),
              subtitle: Text('Dette actuelle : ${fcfa(Paie.detteEnCours(b, id))} · retenue par mois : ${fcfa(e['retenue_mensuelle'] as int)}'),
              onTap: () {
                Navigator.pop(c);
                formulaire(context, 'Dette de ${e['nom']}', [
                  const Champ('montant', 'Montant (FCFA)', nombre: true),
                  Champ('mode', 'Nature', choix: [
                    ('', 'Dette ancienne (sans sortie d’argent aujourd’hui)'),
                    for (final m in Modes.encaissables) (m, 'Prêt versé aujourd’hui : ${Modes.libelles[m]}'),
                  ]),
                  const Champ('motif', 'Motif'),
                  Champ('retenue', 'Retenue par mois sur le salaire (FCFA)', nombre: true, initial: '${e['retenue_mensuelle']}'),
                ], (d, v) => reussir(d, () {
                  final r = int.tryParse(v['retenue']!) ?? 0;
                  if (r != e['retenue_mensuelle']) _enregistrer(s, e, retenueMensuelle: r);
                  final m = int.tryParse(v['montant']!) ?? 0;
                  if (m > 0) Paie.pret(s, employe: id, montant: m, mode: v['mode']!.isEmpty ? null : v['mode'], motif: v['motif']!);
                }, succes: 'Dette enregistrée.'));
              },
            ),
            if (bulletinExiste(b, id, _periode))
              ListTile(
                leading: const Icon(Icons.receipt_long_outlined),
                title: Text('Bulletin de $_libMois'),
                onTap: () {
                  Navigator.pop(c);
                  afficherPdf(context, () => Documents.rapport(b, EtatsPaie.bulletin(b, id, _periode)), 'Bulletin ${e['nom']}');
                },
              ),
            ListTile(
              leading: const Icon(Icons.beach_access_outlined),
              title: const Text('Congé'),
              onTap: () {
                Navigator.pop(c);
                formulaire(context, 'Congé de ${e['nom']}', const [
                  Champ('debut', 'Début (JJ/MM/AAAA)'),
                  Champ('fin', 'Fin (JJ/MM/AAAA)'),
                  Champ('motif', 'Motif'),
                ], (d, v) => reussir(d, () => Paie.conge(s, employe: id, debut: isoDepuisFr(v['debut']!), fin: isoDepuisFr(v['fin']!), motif: v['motif']!),
                    succes: 'Congé enregistré.'));
              },
            ),
          ]),
        ),
      ),
    );
  }

  static void _enregistrer(Session s, Map<String, Object?> e,
          {String? nom, String? entite, int? salaire, int? retenueMensuelle, bool? actif, String? matricule, String? cni, bool? responsable}) =>
      Paie.enregistrerEmploye(s,
          id: e['id'] as String,
          nom: nom ?? e['nom'] as String,
          entite: entite ?? e['entite'] as String,
          poste: e['poste'] as String,
          activite: e['activite'] as String?,
          embauche: e['embauche'] as String?,
          contrat: e['contrat'] as String,
          statut: e['statut'] as String,
          salaireBase: salaire ?? e['salaire_base'] as int,
          primes: e['primes'] as int,
          cnps: e['cnps'] as String,
          paiement: e['paiement'] as String,
          actif: actif ?? e['actif'] == 1,
          matricule: matricule ?? e['matricule'] as String,
          cni: cni ?? e['cni'] as String,
          responsable: responsable ?? e['responsable'] == 1,
          retenueMensuelle: retenueMensuelle ?? e['retenue_mensuelle'] as int);

  /// Calcul du mois : sanctions et retenues sur dette, ajustables pour chacun.
  void _calculer(BuildContext context) {
    final etat = Etat.lire(context);
    final b = etat.base!;
    final employes = Paie.employes(b, _entite, actifs: true);
    final sanction = {for (final e in employes) e['id'] as String: TextEditingController()};
    final retenue = {
      for (final e in employes)
        e['id'] as String: TextEditingController(text: () {
          final d = Paie.detteEnCours(b, e['id'] as String);
          final r = e['retenue_mensuelle'] as int;
          final v = r < d ? r : d;
          return v == 0 ? '' : '$v';
        }())
    };
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Paie de $_libMois'),
        content: SizedBox(
          width: 620,
          height: 480,
          child: Column(children: [
            const Text('Indiquez les sanctions du mois et ce qui est retenu sur les dettes (laissez vide si rien). Les avances sont déduites automatiquement.'),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(children: [
                for (final e in employes)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      Expanded(child: Text('${e['matricule']} ${e['nom']}\n${fcfa(e['salaire_base'] as int)}', style: const TextStyle(fontSize: 13))),
                      SizedBox(
                        width: 110,
                        child: TextField(
                            controller: sanction[e['id']],
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Sanction', isDense: true)),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 110,
                        child: TextField(
                            controller: retenue[e['id']],
                            keyboardType: TextInputType.number,
                            enabled: Paie.detteEnCours(b, e['id'] as String) > 0,
                            decoration: const InputDecoration(labelText: 'Retenue dette', isDense: true)),
                      ),
                    ]),
                  ),
              ]),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Annuler')),
          FilledButton(
            onPressed: () {
              int lire(TextEditingController t) => int.tryParse(t.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
              if (reussir(
                  c,
                  () => Paie.calculer(Etat.lire(c).session!,
                      entite: _entite,
                      periode: _periode,
                      sanctions: {for (final e in sanction.entries) if (lire(e.value) > 0) e.key: lire(e.value)},
                      retenuesDette: {for (final e in retenue.entries) e.key: lire(e.value)}),
                  succes: 'Paie calculée.')) {
                Navigator.pop(c);
              }
            },
            child: const Text('Calculer'),
          ),
        ],
      ),
    );
  }

  /// Paiement : chacun ou tous, avec le moyen de paiement.
  void _payer(BuildContext context) {
    final b = Etat.lire(context).base!;
    final dus = [
      for (final e in Paie.employes(b, _entite))
        if (bulletinExiste(b, e['id'] as String, _periode) && Paie.netAPayer(b, _entite, e['id'] as String) > 0) e
    ];
    final choisis = {for (final e in dus) e['id'] as String};
    var mode = Modes.especes;
    final ref = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, maj) {
        final total = dus.where((e) => choisis.contains(e['id'])).fold<int>(0, (t, e) => t + Paie.netAPayer(b, _entite, e['id'] as String));
        return AlertDialog(
          title: const Text('Payer les salaires'),
          content: SizedBox(
            width: 520,
            height: 480,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ChoixPastilles<String>(options: [for (final m in Modes.encaissables) (m, Modes.libelles[m]!)], valeur: mode, onChanged: (v) => maj(() => mode = v)),
              if (mode != Modes.especes) TextField(controller: ref, decoration: const InputDecoration(labelText: 'Référence (transaction, virement)')),
              const SizedBox(height: 8),
              Row(children: [
                TextButton(onPressed: () => maj(() => choisis.addAll([for (final e in dus) e['id'] as String])), child: const Text('Tout cocher')),
                TextButton(onPressed: () => maj(choisis.clear), child: const Text('Tout décocher')),
              ]),
              Expanded(
                child: ListView(children: [
                  for (final e in dus)
                    CheckboxListTile(
                      dense: true,
                      value: choisis.contains(e['id']),
                      onChanged: (v) => maj(() => v! ? choisis.add(e['id'] as String) : choisis.remove(e['id'])),
                      title: Text('${e['matricule']} ${e['nom']}'),
                      secondary: Text(fcfa(Paie.netAPayer(b, _entite, e['id'] as String)), style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                ]),
              ),
              Text('Total payé : ${fcfa(total)}', style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Annuler')),
            FilledButton(
              onPressed: choisis.isEmpty
                  ? null
                  : () {
                      if (reussir(
                          c,
                          () => Paie.payer(Etat.lire(c).session!,
                              entite: _entite, periode: _periode, mode: mode, reference: ref.text.trim().isEmpty ? null : ref.text.trim(), employes: choisis.toList()),
                          succes: 'Salaires payés.')) {
                        Navigator.pop(c);
                      }
                    },
              child: const Text('Payer'),
            ),
          ],
        );
      }),
    );
  }

  void _employe(BuildContext context, Map<String, Object?>? e) {
    final b = Etat.lire(context).base!;
    formulaire(context, e == null ? 'Nouveau salarié' : 'Fiche de ${e['nom']}', [
      Champ('matricule', 'Matricule', initial: (e?['matricule'] ?? Paie.prochainMatricule(b)) as String),
      Champ('nom', 'Nom et prénoms', initial: (e?['nom'] ?? '') as String),
      Champ('entite', 'Payé par', initial: (e?['entite'] ?? _entite) as String, choix: const [('CS', 'Medical Center'), ('ONG', 'ONG')]),
      Champ('poste', 'Poste', initial: (e?['poste'] ?? '') as String),
      Champ('base', 'Salaire du mois (FCFA)', initial: '${e?['salaire_base'] ?? ''}', nombre: true),
      Champ('primes', 'Primes fixes (FCFA)', initial: '${e?['primes'] ?? 0}', nombre: true),
      Champ('cni', 'N° CNI', initial: (e?['cni'] ?? '') as String),
      Champ('responsable', 'Rôle', initial: '${e?['responsable'] ?? 0}', choix: const [('0', 'Salarié'), ('1', 'Responsable (en tête du tableau)')]),
      Champ('embauche', "Date d'embauche (JJ/MM/AAAA, facultatif)", initial: e?['embauche'] == null ? '' : dateFr(depuisIso(e!['embauche'] as String))),
      Champ('paiement', 'Banque ou mobile money (facultatif)', initial: (e?['paiement'] ?? '') as String),
      Champ('cnps', 'N° CNPS (facultatif)', initial: (e?['cnps'] ?? '') as String),
      Champ('actif', 'Situation', initial: '${e?['actif'] ?? 1}', choix: const [('1', 'En poste'), ('0', 'Parti (retiré de la paie)')]),
    ], (c, v) => reussir(c, () => Paie.enregistrerEmploye(Etat.lire(c).session!,
        id: e?['id'] as String?, nom: v['nom']!, entite: v['entite']!, poste: v['poste']!, activite: e?['activite'] as String?,
        embauche: v['embauche']!.isEmpty ? null : isoDepuisFr(v['embauche']!), contrat: (e?['contrat'] ?? '') as String, statut: (e?['statut'] ?? 'salarie') as String,
        salaireBase: int.tryParse(v['base']!) ?? 0, primes: int.tryParse(v['primes']!) ?? 0, cnps: v['cnps']!, paiement: v['paiement']!,
        actif: v['actif'] == '1', matricule: v['matricule'], cni: v['cni']!, responsable: v['responsable'] == '1',
        retenueMensuelle: (e?['retenue_mensuelle'] ?? 0) as int), succes: 'Fiche enregistrée.'));
  }
}

/// Taux de cotisations (à 0 tant que la structure ne déclare pas).
class _Rubriques extends StatelessWidget {
  final String periode;
  final bool ok;
  const _Rubriques({required this.periode, required this.ok});

  @override
  Widget build(BuildContext context) {
    final etat = Etat.de(context);
    final b = etat.base!;
    final s = etat.session!;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text('Cotisations (CNPS, impôts)', style: TextStyle(fontWeight: FontWeight.w700)),
      subtitle: const Text('À 0 % tant que la structure ne déclare pas'),
      children: [
        Card(
          child: Column(children: [
            for (final r in Paie.rubriques(b, periode))
              ListTile(
                dense: true,
                title: Text('${r['libelle']}'),
                subtitle: Text('${r['nature'] == 'retenue_salariale' ? 'Retenue sur salaire' : 'Charge de la structure'} · ${r['organisme']}'),
                trailing: TextButton(
                  onPressed: !ok
                      ? null
                      : () => formulaire(context, '${r['libelle']}', [
                            Champ('taux', 'Taux en pour dix mille (420 = 4,20 %)', initial: '${r['taux']}', nombre: true),
                            Champ('plafond', 'Plafond de la base (0 = aucun)', initial: '${r['plafond']}', nombre: true),
                            Champ('depuis', 'Applicable à partir du (JJ/MM/AAAA)', initial: dateFr(depuisIso('$periode-01'))),
                          ], (c, v) => reussir(c, () => Paie.enregistrerRubrique(s,
                              code: r['code'] as String, libelle: r['libelle'] as String, nature: r['nature'] as String, organisme: r['organisme'] as String,
                              taux: int.tryParse(v['taux']!) ?? 0, plafond: int.tryParse(v['plafond']!) ?? 0, depuis: isoDepuisFr(v['depuis']!)), succes: 'Taux enregistré.')),
                  child: Text('${((r['taux'] as int) / 100).toStringAsFixed(2).replaceAll('.', ',')} %'),
                ),
              ),
          ]),
        ),
      ],
    );
  }
}

/// Montant sans « FCFA » pour les tableaux serrés.
String montantCourt(int m) => fcfa(m, unite: false);

class EcranImmobilisations extends StatefulWidget {
  const EcranImmobilisations({super.key});
  @override
  State<EcranImmobilisations> createState() => _EcranImmobilisationsState();
}

class _EcranImmobilisationsState extends State<EcranImmobilisations> {
  String _entite = 'CS';

  @override
  Widget build(BuildContext context) {
    final etat = Etat.de(context);
    final b = etat.base!;
    final s = etat.session!;
    final ok = s.peut('immobilisations', 'creer');
    final aujourdhui = dateIso(b.maintenant);
    final liste = b.lignes(
        'SELECT i.*, c.libelle AS cat FROM immobilisations i JOIN categories_immobilisations c ON c.code=i.categorie WHERE i.entite=? ORDER BY i.date_sortie IS NOT NULL, i.numero',
        [_entite]);
    return PageContenu(enfants: [
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        ChoixPastilles<String>(options: _entites, valeur: _entite, onChanged: (v) => setState(() => _entite = v)),
        if (ok) FilledButton.icon(onPressed: () => _acquerir(context), icon: const Icon(Icons.add), label: const Text('Nouvelle acquisition')),
        if (ok)
          OutlinedButton(
            onPressed: () {
              final op = executer(context, () => Immobilisations.amortir(s, entite: _entite, periode: aujourdhui.substring(0, 7)));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(op == null ? 'Aucune dotation à passer pour ce mois.' : 'Amortissements du mois comptabilisés.')));
              }
            },
            child: const Text('Passer les amortissements du mois'),
          ),
        OutlinedButton(
          onPressed: () => afficherPdf(context, () => Documents.rapport(b, EtatsImmobilisations.registre(b, _entite, aujourdhui)), 'Registre des immobilisations'),
          child: const Text('Registre (PDF)'),
        ),
        OutlinedButton(
          onPressed: () => afficherPdf(context, () => Documents.rapport(b, EtatsImmobilisations.ficheInventaire(b, _entite)), 'Inventaire des biens'),
          child: const Text("Fiche d'inventaire"),
        ),
      ]),
      const SizedBox(height: 16),
      if (liste.isEmpty) const EtatVide('Aucune immobilisation enregistrée.'),
      Card(
        child: Column(children: [
          for (final i in liste)
            ListTile(
              title: Text('${i['designation']}${i['date_sortie'] != null ? ' (sorti : ${i['motif_sortie']})' : ''}'),
              subtitle: Text('${i['numero']} · ${i['cat']} · ${i['localisation']} · acquis le ${dateFr(depuisIso(i['date_acquisition'] as String))}'),
              trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
                Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(fcfa(i['valeur'] as int), style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text('Valeur nette ${fcfa((i['valeur'] as int) - (i['amorti'] as int))}', style: const TextStyle(fontSize: 12)),
                ]),
                if (ok && i['date_sortie'] == null)
                  IconButton(
                    tooltip: 'Sortie (cession, rebut, perte)',
                    icon: const Icon(Icons.logout),
                    onPressed: () => formulaire(context, 'Sortie : ${i['designation']}', [
                      const Champ('motif', 'Motif', choix: [('cession', 'Cession (vente)'), ('rebut', 'Mise au rebut'), ('perte', 'Perte ou vol')]),
                      const Champ('prix', 'Prix de cession (FCFA)', nombre: true, initial: '0'),
                    ], (c, v) => reussir(c, () => Immobilisations.sortir(s, i['id'] as String, motif: v['motif']!, prixCession: int.tryParse(v['prix']!) ?? 0),
                        succes: 'Sortie enregistrée.')),
                  ),
              ]),
            ),
        ]),
      ),
    ]);
  }

  void _acquerir(BuildContext context) {
    final b = Etat.lire(context).base!;
    formulaire(context, 'Nouvelle acquisition', [
      const Champ('designation', 'Désignation'),
      Champ('categorie', 'Catégorie', choix: [
        for (final c in b.lignes('SELECT * FROM categories_immobilisations ORDER BY libelle')) (c['code'] as String, '${c['libelle']} (${c['duree_mois']} mois)')
      ]),
      const Champ('valeur', "Valeur d'acquisition (FCFA)", nombre: true),
      const Champ('origine', 'Origine', choix: [('achat', 'Achat'), ('don', 'Don')]),
      Champ('paiement', 'Paiement (achat)', choix: [('', 'À crédit (dette fournisseur)'), for (final m in Modes.encaissables) (m, 'Payé : ${Modes.libelles[m]}')]),
      const Champ('localisation', 'Localisation'),
      Champ('activite', 'Service affecté', choix: [
        ('', 'Aucun'),
        for (final a in b.lignes('SELECT code, libelle FROM activites WHERE entite=? AND actif=1', [_entite])) (a['code'] as String, a['libelle'] as String)
      ]),
    ], (c, v) => reussir(c, () => Immobilisations.acquerir(Etat.lire(c).session!,
        entite: _entite, designation: v['designation']!, categorie: v['categorie']!, valeur: int.tryParse(v['valeur']!) ?? 0, origine: v['origine']!,
        mode: v['paiement']!.isEmpty ? null : v['paiement'], localisation: v['localisation']!, activite: v['activite']!.isEmpty ? null : v['activite']),
        succes: 'Immobilisation enregistrée.'));
  }
}
