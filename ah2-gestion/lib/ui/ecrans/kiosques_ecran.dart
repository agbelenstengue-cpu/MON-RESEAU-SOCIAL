/// Kiosques de restauration : remettre de l'argent pour le marché,
/// enregistrer les achats, recevoir les versements (jour ou semaine),
/// suivre ce qui reste au kiosque et le résultat.
library;

import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../modules/kiosques/kiosques.dart';
import '../../noyau/outils.dart';
import '../../pdf/documents.dart';
import '../../rapports/etats_ventes.dart';
import '../../rapports/modele.dart';
import '../etat_app.dart';
import '../theme.dart';
import '../widgets/commun.dart';
import '../widgets/formulaire.dart';
import '../widgets/pdf_ui.dart';

class EcranKiosques extends StatefulWidget {
  const EcranKiosques({super.key});
  @override
  State<EcranKiosques> createState() => _EcranKiosquesState();
}

class _EcranKiosquesState extends State<EcranKiosques> {
  bool _semaine = false;

  @override
  Widget build(BuildContext context) {
    final etat = Etat.de(context);
    final b = etat.base!;
    final s = etat.session!;
    final jour = dateIso(b.maintenant);
    final p = _semaine ? Periode.semaine(jour) : Periode.mois(jour);
    final ks = Kiosques.liste(b);
    final ok = s.peut('caisse', 'creer');
    return PageContenu(enfants: [
      Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
        ChoixPastilles<bool>(options: const [(true, 'Cette semaine'), (false, 'Ce mois')], valeur: _semaine, onChanged: (v) => setState(() => _semaine = v)),
        OutlinedButton.icon(
          onPressed: () {
            final r = EtatsVentes.kiosques(b, p);
            afficherPdf(context, () => Documents.rapport(b, r), r.nomFichier);
          },
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: const Text('Situation des kiosques (PDF)'),
        ),
        if (s.peut('parametrage', 'creer') && etat.estCentral)
          TextButton.icon(
            onPressed: () => formulaire(context, 'Nouveau kiosque', const [Champ('nom', 'Nom du kiosque')],
                (c, v) => reussir(c, () => Kiosques.creer(s, v['nom']!), succes: 'Kiosque ajouté.')),
            icon: const Icon(Icons.add_business_outlined),
            label: const Text('Ajouter un kiosque'),
          ),
      ]),
      const SizedBox(height: 6),
      Text(p.libelle, style: TextStyle(color: Theme.of(context).hintColor)),
      const SizedBox(height: 12),
      for (final k in ks)
        () {
          final code = k['code'] as String;
          final x = Kiosques.situation(b, code, p.du, p.au);
          final v = Kiosques.aVerser(b, code);
          final glace = code == 'KIOSQG' || (k['libelle'] as String).toLowerCase().contains('glace');
          final recents = b.lignes(
              "SELECT uuid, type, date_op, piece, donnees FROM operations WHERE type IN ('kiosque_remise','kiosque_versement') "
              "AND json_extract(donnees,'\$.kiosque')=? AND uuid NOT IN (SELECT uuid_annule FROM annulations) ORDER BY seq DESC LIMIT 6",
              [code]);
          Widget chiffre(String l, int v, {Color? c}) => Padding(
                padding: const EdgeInsets.only(right: 22, bottom: 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                  Text(fcfa(v), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: c)),
                ]),
              );
          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Carte(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.restaurant_outlined, color: Couleurs.primaire),
                  const SizedBox(width: 8),
                  Expanded(child: Text(k['libelle'] as String, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17))),
                  if (s.peut('parametrage', 'creer') && etat.estCentral)
                    IconButton(
                      tooltip: 'Renommer',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => formulaire(context, 'Renommer', [Champ('nom', 'Nom du kiosque', initial: k['libelle'] as String)],
                          (c, v) => reussir(c, () => Kiosques.renommer(s, code, v['nom']!), succes: 'Kiosque renommé.')),
                    ),
                ]),
                const SizedBox(height: 8),
                Wrap(children: [
                  chiffre('Argent remis', x['remis']!),
                  chiffre('Achats (marché)', x['achats']!),
                  chiffre('Versements reçus', x['verse']!, c: Couleurs.hausse),
                  chiffre('Résultat', x['resultat']!, c: x['resultat']! < 0 ? Couleurs.baisse : Couleurs.hausse),
                  chiffre('Argent encore au kiosque', x['en_main']!),
                  if (v['attendu']! > 0) chiffre('Reste à verser (marchandise confiée)', v['reste']!, c: v['reste']! > 0 ? Couleurs.stable : Couleurs.hausse),
                ]),
                if (recents.isNotEmpty) ...[
                  const Divider(),
                  for (final o in recents)
                    () {
                      final d = jsonDecode(o['donnees'] as String) as Map;
                      final remise = o['type'] == 'kiosque_remise';
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(remise ? Icons.icecream_outlined : Icons.savings_outlined, size: 20),
                        title: Text(remise
                            ? 'Confié : ${d['quantite']} ${d['unite']} de ${d['designation']} (à verser ${fcfa(d['attendu'] as int)})'
                            : 'Versé : ${fcfa(d['montant'] as int)}${(d['periode'] as String?)?.isNotEmpty == true ? ' · ${d['periode']}' : ''}'),
                        subtitle: Text(dateFr(depuisIso(o['date_op'] as String))),
                        trailing: ok && peutAnnuler(context, o['uuid'] as String)
                            ? IconButton(
                                tooltip: 'Supprimer (erreur de saisie)',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => annulerOperation(context, o['uuid'] as String))
                            : null,
                      );
                    }(),
                ],
                if (ok) ...[
                  const SizedBox(height: 6),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.savings_outlined),
                      label: const Text('Versement reçu'),
                      onPressed: () => formulaire(context, 'Versement de ${k['libelle']}', [
                        Champ('montant', 'Montant versé (FCFA)', nombre: true,
                            aide: v['reste']! > 0 ? 'Reste à verser : ${fcfa(v['reste']!)}' : null),
                        const Champ('periode', 'Pour (ex. ventes du jour, semaine du 24 au 29)'),
                        const Champ('par', 'Versé par'),
                      ], (c, v) => reussir(
                          c,
                          () => Kiosques.verser(s, kiosque: code, montant: int.tryParse(v['montant']!) ?? 0, periode: v['periode']!, versePar: v['par']!),
                          succes: 'Versement enregistré dans la caisse principale.')),
                    ),
                    OutlinedButton.icon(
                      icon: Icon(glace ? Icons.icecream_outlined : Icons.inventory_2_outlined),
                      label: Text(glace ? 'Crème remise' : 'Marchandise confiée'),
                      onPressed: () => formulaire(context, 'Marchandise confiée à ${k['libelle']}', [
                        Champ('designation', 'Quoi', initial: glace ? 'Crème glacée' : ''),
                        Champ('quantite', 'Quantité (ex. 1 ou 0,5)', initial: '1'),
                        Champ('unite', 'Unité', initial: glace ? 'kg' : 'unité'),
                        Champ('prix', 'Prix de vente par unité (FCFA)', nombre: true, initial: glace ? '12000' : ''),
                      ], (c, v) => reussir(
                          c,
                          () => Kiosques.confier(s,
                              kiosque: code,
                              designation: v['designation']!,
                              quantite: double.tryParse(v['quantite']!.replaceAll(',', '.')) ?? 0,
                              unite: v['unite']!,
                              prixUnitaire: int.tryParse(v['prix']!) ?? 0),
                          succes: 'Enregistré : le montant à verser est suivi jusqu’à ce qu’il soit soldé.')),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.shopping_basket_outlined),
                      label: const Text('Achat au marché'),
                      onPressed: () => formulaire(context, 'Achat pour ${k['libelle']}', const [
                        Champ('montant', 'Montant (FCFA)', nombre: true),
                        Champ('motif', 'Quoi (vivres, boisson, gaz…)'),
                        Champ('ou', 'Où (marché, fournisseur)', initial: 'Marché'),
                        Champ('paye', 'Payé avec', choix: [('kiosque', 'L’argent remis au kiosque'), ('principale', 'La caisse principale')]),
                      ], (c, v) => reussir(
                          c,
                          () => Kiosques.acheter(s,
                              kiosque: code,
                              montant: int.tryParse(v['montant']!) ?? 0,
                              motif: v['motif']!,
                              beneficiaire: v['ou']!,
                              parCaissePrincipale: v['paye'] == 'principale'),
                          succes: 'Achat enregistré.')),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.payments_outlined),
                      label: const Text('Remettre de l’argent'),
                      onPressed: () => formulaire(context, 'Argent remis à ${k['libelle']}', const [
                        Champ('montant', 'Montant (FCFA)', nombre: true),
                        Champ('remis', 'Remis par', initial: 'Le comptable'),
                        Champ('recu', 'Reçu par (cuisinière)'),
                      ], (c, v) => reussir(
                          c,
                          () => Kiosques.remettre(s,
                              kiosque: code, montant: int.tryParse(v['montant']!) ?? 0, remisPar: v['remis']!, recuPar: v['recu']!.isEmpty ? '${k['libelle']}' : v['recu']!),
                          succes: 'Argent remis : sorti de la caisse principale.')),
                    ),
                  ]),
                ],
              ]),
            ),
          );
        }(),
      if (ks.isEmpty) const EtatVide('Aucun kiosque.', icone: Icons.restaurant_outlined),
      Text('Argent remis : sort de la caisse principale vers le kiosque. Achats : payés avec cet argent (ou par la caisse principale). '
          'Versements : les ventes rapportées entrent dans la caisse principale. Résultat = versements − achats.',
          style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
    ]);
  }
}
