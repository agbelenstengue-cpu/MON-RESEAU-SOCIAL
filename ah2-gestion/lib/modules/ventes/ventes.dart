/// Ventes de produits et services en un seul geste : produits (miel,
/// remèdes, médicaments) retirés du stock et services (massages,
/// consultations…) ; l'argent va dans la caisse, la banque ou le mobile
/// money choisi.
library;

import '../../noyau/operations.dart';
import '../../noyau/outils.dart';
import '../../noyau/session.dart';
import '../depenses/accords.dart';
import '../parametrage/parametrage.dart';
import '../actes/actes.dart';
import '../stocks/stocks.dart';
import '../tresorerie/tresorerie.dart';

class ArticleVente {
  /// Code produit (stock) ou code acte (service).
  final String code;
  final bool service;
  final int quantite;

  /// Prix unitaire modifié pour ce produit (sinon le prix en vigueur).
  final int? prix;

  /// Vente en gros : [quantite] est un nombre de boîtes, au prix de la boîte.
  final bool gros;
  const ArticleVente(this.code, {this.service = false, this.quantite = 1, this.prix, this.gros = false});
}

class Ventes {
  /// Enregistre la vente ; renvoie les pièces produites (une par stock et
  /// une par service). Avec un OK du responsable ([okNature] : gratuit,
  /// moitie, montant, sans_paiement), les produits sortent quand même du stock
  /// au prix accordé, et l'OK est noté dans le cahier.
  static List<Operation> vendre(Session s,
      {required List<ArticleVente> articles,
      String mode = Modes.especes,
      String? reference,
      String? patient,
      String? client,
      String? okNature,
      int okMontant = 0,
      String okMotif = '',
      String okCategorie = 'externe'}) {
    final b = s.base;
    return b.transaction(() {
      if (articles.isEmpty) throw const RegleMetier('Ajoutez au moins un produit ou un service.');
      final jour = dateIso(b.maintenant);
      // Montant normal de chaque article.
      final normaux = <int>[];
      for (final a in articles) {
        if (a.service) {
          normaux.add(Parametrage.tarif(b, a.code, jour) * a.quantite);
        } else {
          final p = Stocks.produit(b, a.code);
          final c = (p['contenance'] as int?) ?? 1;
          normaux.add(a.gros && c > 1 ? a.quantite * (a.prix ?? (p['prix_gros'] as int)) : a.quantite * (a.prix ?? (p['prix_vente'] as int)));
        }
      }
      final totalNormal = normaux.fold<int>(0, (t, x) => t + x);
      var montants = List<int>.of(normaux);
      if (okNature != null) {
        if (okMotif.trim().length < 3) throw const RegleMetier('Le motif de l’OK est obligatoire.');
        final cible = switch (okNature) {
          'gratuit' => 0,
          'moitie' => (totalNormal / 2).round(),
          'montant' => okMontant,
          'sans_paiement' => totalNormal,
          _ => throw const RegleMetier('Nature de l’OK inconnue.'),
        };
        if (cible < 0 || cible > totalNormal) throw RegleMetier('Le montant convenu doit être entre 0 et ${fcfa(totalNormal)}.');
        if (okNature == 'sans_paiement') {
          if (patient == null) throw const RegleMetier('Un OK sans paiement préalable doit être rattaché à un patient enregistré (pour suivre ce qu’il doit).');
          mode = Modes.credit;
        }
        // Répartition du montant accordé sur les articles, sans arrondi perdu.
        var reste = cible;
        montants = [
          for (var i = 0; i < normaux.length; i++)
            () {
              final m = i == normaux.length - 1 ? reste : (totalNormal == 0 ? 0 : (cible * normaux[i] / totalNormal).round());
              reste -= m;
              return m;
            }()
        ];
      }
      final gratuitTotal = okNature != null && okNature != 'sans_paiement' && montants.every((m) => m == 0);
      final ops = <Operation>[];
      final parStock = <String, List<LigneStock>>{};
      for (var i = 0; i < articles.length; i++) {
        final a = articles[i];
        if (a.service) continue;
        final p = Stocks.produit(b, a.code);
        final c = (p['contenance'] as int?) ?? 1;
        final gros = a.gros && c > 1;
        if (gros && okNature == null && (a.prix ?? (p['prix_gros'] as int)) <= 0) {
          throw RegleMetier('Fixez d’abord le prix de vente de la ${p['unite_gros']} de ${p['designation']}.');
        }
        final q = gros ? a.quantite * c : a.quantite;
        final lib = gros
            ? '${a.quantite} ${p['unite_gros']}${a.quantite > 1 ? 's' : ''}'
            : (c > 1 ? '${a.quantite} ${p['unite']}${a.quantite > 1 ? 's' : ''}' : null);
        parStock.putIfAbsent(p['stock'] as String, () => []).add(LigneStock(a.code, q, montant: montants[i], libelle: lib));
      }
      final nomClient = patient == null ? ((client ?? '').trim().isEmpty ? 'Client divers' : client!.trim()) : null;
      for (final e in parStock.entries) {
        if (gratuitTotal) {
          ops.add(Stocks.sortir(s, stock: e.key, type: 'distribution', lignes: e.value, patient: patient,
              beneficiaires: 'OK du responsable : ${nomClient ?? 'patient'} (${okMotif.trim()})'));
        } else {
          ops.add(Stocks.sortir(s, stock: e.key, type: 'vente', lignes: e.value, mode: mode, reference: reference, patient: patient, client: client));
        }
      }
      final parService = <String, List<DemandeActe>>{};
      for (var i = 0; i < articles.length; i++) {
        final a = articles[i];
        if (!a.service) continue;
        final act = b.valeur('SELECT activite FROM actes_catalogue WHERE code=? AND actif=1', [a.code]) as String? ??
            (throw RegleMetier('Service inconnu : ${a.code}'));
        parService.putIfAbsent(act, () => []).add(DemandeActe(a.code, quantite: a.quantite, remise: gratuitTotal ? 0 : normaux[i] - montants[i]));
      }
      for (final e in parService.entries) {
        final avecRemise = e.value.any((d) => d.remise > 0);
        ops.add(Actes.enregistrer(s,
            activite: e.key,
            actes: e.value,
            mode: gratuitTotal ? Modes.gratuit : mode,
            reference: reference,
            patient: patient,
            client: client,
            motifGratuite: gratuitTotal ? 'OK du responsable' : null,
            motifRemise: avecRemise ? 'OK du responsable : ${okMotif.trim()}' : null,
            accordResponsable: okNature != null));
      }
      if (okNature != null) {
        Accords.noter(s,
            patient: patient,
            beneficiaire: (client ?? '').trim().isEmpty ? 'Client divers' : client!,
            categorie: okCategorie,
            nature: okNature,
            montant: okNature == 'montant' || okNature == 'moitie' ? montants.fold<int>(0, (t, x) => t + x) : 0,
            services: 'Vente : ${[for (final o in ops) o.piece].join(', ')}',
            motif: okMotif);
      }
      return ops;
    });
  }
}
