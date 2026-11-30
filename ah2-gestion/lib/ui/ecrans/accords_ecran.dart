/// Cahier des « OK » du responsable : noter, à chaque fois, l'examen ou le
/// soin accordé sans paiement préalable, à moitié ou pour un montant
/// convenu, avec le patient, le motif et l'heure.
library;

import 'package:material_ui/material_ui.dart';

import '../../modules/depenses/accords.dart';
import '../../noyau/outils.dart';
import '../../pdf/documents.dart';
import '../../rapports/etats_suivi_audit.dart';
import '../../rapports/modele.dart';
import '../etat_app.dart';
import '../theme.dart';
import '../widgets/commun.dart';
import '../widgets/pdf_ui.dart';
import 'patients.dart';

class EcranAccords extends StatefulWidget {
  const EcranAccords({super.key});
  @override
  State<EcranAccords> createState() => _EcranAccordsState();
}

class _EcranAccordsState extends State<EcranAccords> {
  String? _patient;
  final _nom = TextEditingController();
  String _categorie = 'externe';
  String _nature = 'sans_paiement';
  final _montant = TextEditingController();
  final _motif = TextEditingController();
  String _services = 'Tous les services';
  DateTime? _jour;

  @override
  Widget build(BuildContext context) {
    final etat = Etat.de(context);
    final b = etat.base!;
    final s = etat.session!;
    final jour = _jour ?? b.maintenant;
    final liste = Accords.duJour(b, dateIso(jour));
    final patient = _patient == null ? null : b.ligne('SELECT * FROM patients WHERE id=?', [_patient]);
    final services = [
      'Tous les services',
      for (final a in b.lignes('SELECT libelle FROM activites WHERE actif=1 AND service=1 ORDER BY libelle')) a['libelle'] as String,
    ];
    return PageContenu(largeurMax: 900, enfants: [
      if (s.peut('actes', 'creer'))
        Carte(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Noter un OK', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            const Text('L’heure est notée automatiquement.'),
            const SizedBox(height: 12),
            ChoixPastilles<String>(
              options: const [('externe', 'Patient externe'), ('interne', 'Patient interne (hospitalisé, désintox)')],
              valeur: _categorie,
              onChanged: (v) => setState(() => _categorie = v),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: patient != null
                    ? Text('${patient['nom']} ${patient['prenoms']} (${patient['numero_dossier']})', style: const TextStyle(fontWeight: FontWeight.w600))
                    : TextField(controller: _nom, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Nom du patient')),
              ),
              TextButton(
                onPressed: () async {
                  if (_patient != null) return setState(() => _patient = null);
                  final id = await choisirPatient(context);
                  if (id != null) setState(() => _patient = id);
                },
                child: Text(_patient == null ? 'Choisir un patient enregistré' : 'Changer'),
              ),
            ]),
            const SizedBox(height: 12),
            const Text('Ce qui est accordé', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            ChoixPastilles<String>(
              options: [for (final e in Accords.natures.entries) (e.key, e.value)],
              valeur: _nature,
              onChanged: (v) => setState(() => _nature = v),
            ),
            if (_nature == 'montant' || _nature == 'moitie') ...[
              const SizedBox(height: 10),
              ChampMontant(
                  controleur: _montant,
                  libelle: _nature == 'montant' ? 'Montant convenu pour l’ensemble (FCFA)' : 'Montant payé (FCFA, facultatif)'),
            ],
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _services,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Services concernés'),
              items: [for (final x in services) DropdownMenuItem(value: x, child: Text(x))],
              onChanged: (v) => setState(() => _services = v!),
            ),
            const SizedBox(height: 10),
            TextField(controller: _motif, decoration: const InputDecoration(labelText: 'Motif (obligatoire)', hintText: 'ex. urgence, indigent, membre du personnel…')),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                icon: const Icon(Icons.check),
                label: const Text('Enregistrer l’OK'),
                onPressed: () {
                  if (executer(
                          context,
                          () => Accords.noter(s,
                              patient: _patient,
                              beneficiaire: _nom.text,
                              categorie: _categorie,
                              nature: _nature,
                              montant: lireMontant(_montant),
                              services: _services,
                              motif: _motif.text),
                          succes: 'OK enregistré.') !=
                      null) {
                    setState(() {
                      _patient = null;
                      _nom.clear();
                      _montant.clear();
                      _motif.clear();
                      _jour = null;
                    });
                  }
                },
              ),
            ),
          ]),
        ),
      const SizedBox(height: 16),
      Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('OK du ${dateFr(jour)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        OutlinedButton.icon(
          icon: const Icon(Icons.event),
          label: const Text('Autre jour'),
          onPressed: () async {
            final d = await showDatePicker(context: context, initialDate: jour, firstDate: DateTime(2020), lastDate: b.maintenant);
            if (d != null) setState(() => _jour = d);
          },
        ),
        OutlinedButton.icon(
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: const Text('Cahier du mois (PDF)'),
          onPressed: () {
            final r = EtatsAudit.accords(b, Periode.mois(dateIso(jour)));
            afficherPdf(context, () => Documents.rapport(b, r), r.nomFichier);
          },
        ),
      ]),
      const SizedBox(height: 8),
      if (liste.isEmpty)
        const EtatVide('Aucun OK ce jour.', icone: Icons.verified_outlined)
      else
        Card(
          child: Column(children: [
            for (final a in liste)
              ListTile(
                leading: const Icon(Icons.verified_outlined, color: Couleurs.primaire),
                title: Text('${heureFr(DateTime.parse(a['horodatage'] as String))} · ${a['beneficiaire']} (${a['categorie']})',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${libelleAccord(a)} · ${a['services']}\nMotif : ${a['motif']}'),
                isThreeLine: true,
                trailing: peutAnnuler(context, a['uuid_op'] as String)
                    ? IconButton(
                        tooltip: 'Annuler (erreur de saisie)',
                        icon: const Icon(Icons.block_outlined),
                        onPressed: () => annulerOperation(context, a['uuid_op'] as String),
                      )
                    : null,
              ),
          ]),
        ),
    ]);
  }
}
