/// Affichage des documents PDF dans l'application, puis : Enregistrer,
/// Partager (WhatsApp, e-mail…), Imprimer (imprimante Wi-Fi ou Bluetooth).
library;

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../pdf/documents.dart';
import '../../noyau/operations.dart';
import '../etat_app.dart';
import 'commun.dart';
import 'enregistrer_fichier.dart';

Future<void> afficherPdf(BuildContext context, Future<Uint8List> Function() fabriquer, String nom, {String? operation}) async {
  final octets = await fabriquer();
  if (!context.mounted) return;
  await garderCopie(octets, '$nom.pdf');
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => VisionneusePdf(octets: octets, nom: nom, operation: operation)));
}

/// Annule une opération saisie par erreur : contre-opération avec motif,
/// tracée dans l'audit (l'opération d'origine reste visible, barrée).
Future<bool> annulerOperation(BuildContext context, String uuid) async {
  final etat = Etat.lire(context);
  final b = etat.base!;
  final op = Operations.lire(b, uuid);
  if (op == null) return false;
  final motif = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('Annuler ${op.piece ?? 'cette opération'}'),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('L’opération est annulée par une contre-opération : les montants, la caisse, le stock et la comptabilité sont rétablis. '
              'Elle reste visible dans l’historique, marquée annulée.'),
          const SizedBox(height: 12),
          TextField(controller: motif, autofocus: true, decoration: const InputDecoration(labelText: 'Motif (obligatoire)', hintText: 'ex. saisie en double, montant erroné')),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Ne pas annuler')),
        FilledButton(
          onPressed: () {
            if (executer(c, () => Operations.annuler(Etat.lire(c).session!, uuid, motif.text), succes: '${op.piece ?? 'Opération'} annulée.') != null) {
              Navigator.pop(c, true);
            }
          },
          child: const Text('Annuler l’opération'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// L'opération peut-elle être annulée par l'utilisateur connecté ?
bool peutAnnuler(BuildContext context, String uuid) {
  final etat = Etat.lire(context);
  final b = etat.base!;
  final op = Operations.lire(b, uuid);
  if (op == null || Operations.estAnnulee(b, uuid)) return false;
  final t = Operations.typeDe(op.type);
  return t.annulable && etat.session!.peut(t.module, 'annuler');
}

/// Visionneuse plein écran.
class VisionneusePdf extends StatelessWidget {
  final Uint8List octets;
  final String nom;

  /// Opération affichée (reçu) : permet de l'annuler depuis la visionneuse.
  final String? operation;
  const VisionneusePdf({super.key, required this.octets, required this.nom, this.operation});

  @override
  Widget build(BuildContext context) {
    final etroit = MediaQuery.sizeOf(context).width < 600;
    Widget bouton(IconData i, String t, VoidCallback f) => etroit
        ? IconButton(tooltip: t, icon: Icon(i), onPressed: f)
        : TextButton.icon(onPressed: f, icon: Icon(i), label: Text(t));
    return Scaffold(
      appBar: AppBar(
        title: Text(nom, overflow: TextOverflow.ellipsis),
        actions: [
          bouton(Icons.download_outlined, 'Enregistrer', () => enregistrerSous(context, octets, '$nom.pdf')),
          bouton(Icons.share_outlined, 'Partager', () => partagerFichier(octets, '$nom.pdf')),
          bouton(Icons.print_outlined, 'Imprimer', () => Printing.layoutPdf(onLayout: (_) async => octets, name: nom)),
          if (operation != null && peutAnnuler(context, operation!))
            bouton(Icons.block_outlined, 'Annuler l’opération', () async {
              if (await annulerOperation(context, operation!) && context.mounted) Navigator.pop(context);
            }),
          const SizedBox(width: 8),
        ],
      ),
      body: PdfPreview(
        build: (_) async => octets,
        useActions: false,
        canChangeOrientation: false,
        canChangePageFormat: false,
        canDebug: false,
        pdfFileName: '$nom.pdf',
      ),
    );
  }
}

Future<void> afficherRecu(BuildContext context, String uuidOp) {
  final b = Etat.lire(context).base!;
  final piece = b.valeur('SELECT piece FROM operations WHERE uuid=?', [uuidOp]) as String? ?? 'recu';
  return afficherPdf(context, () => Documents.recu(b, uuidOp), piece, operation: uuidOp);
}
