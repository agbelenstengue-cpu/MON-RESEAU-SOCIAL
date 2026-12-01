/// Ventes de produits et services en un seul geste : produits (miel,
/// remèdes, médicaments) retirés du stock et services (massages,
/// consultations…) ; l'argent va dans la caisse, la banque ou le mobile
/// money choisi.
library;

import '../../noyau/operations.dart';
import '../../noyau/outils.dart';
import '../../noyau/session.dart';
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
  /// Enregistre la vente ; renvoie les pièces produites (une par stock et une par service).
  static List<Operation> vendre(Session s,
      {required List<ArticleVente> articles, String mode = Modes.especes, String? reference, String? patient, String? client}) {
    final b = s.base;
    return b.transaction(() {
      if (articles.isEmpty) throw const RegleMetier('Ajoutez au moins un produit ou un service.');
      final ops = <Operation>[];
      final parStock = <String, List<LigneStock>>{};
      for (final a in articles.where((a) => !a.service)) {
        final p = Stocks.produit(b, a.code);
        final c = (p['contenance'] as int?) ?? 1;
        if (a.gros && c > 1) {
          final pg = a.prix ?? (p['prix_gros'] as int);
          if (pg <= 0) throw RegleMetier('Fixez d’abord le prix de vente de la ${p['unite_gros']} de ${p['designation']}.');
          parStock.putIfAbsent(p['stock'] as String, () => []).add(LigneStock(a.code, a.quantite * c,
              montant: a.quantite * pg, libelle: '${a.quantite} ${p['unite_gros']}${a.quantite > 1 ? 's' : ''}'));
        } else {
          parStock.putIfAbsent(p['stock'] as String, () => []).add(LigneStock(a.code, a.quantite,
              prix: a.prix, libelle: c > 1 ? '${a.quantite} ${p['unite']}${a.quantite > 1 ? 's' : ''}' : null));
        }
      }
      for (final e in parStock.entries) {
        ops.add(Stocks.sortir(s, stock: e.key, type: 'vente', lignes: e.value, mode: mode, reference: reference, patient: patient, client: client));
      }
      final parService = <String, List<DemandeActe>>{};
      for (final a in articles.where((a) => a.service)) {
        final act = b.valeur('SELECT activite FROM actes_catalogue WHERE code=? AND actif=1', [a.code]) as String? ??
            (throw RegleMetier('Service inconnu : ${a.code}'));
        parService.putIfAbsent(act, () => []).add(DemandeActe(a.code, quantite: a.quantite));
      }
      for (final e in parService.entries) {
        ops.add(Actes.enregistrer(s, activite: e.key, actes: e.value, mode: mode, reference: reference, patient: patient, client: client));
      }
      return ops;
    });
  }
}
