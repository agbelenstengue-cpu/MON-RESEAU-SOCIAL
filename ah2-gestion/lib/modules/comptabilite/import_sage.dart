/// Import d'écritures exportées de Sage (fichier texte ou CSV). Les colonnes
/// sont reconnues par leur titre (journal, date, pièce, compte, libellé,
/// débit, crédit) ou, sans titre, dans l'ordre habituel de l'export Sage :
/// journal ; date ; pièce ; compte ; libellé ; débit ; crédit.
library;

import 'dart:convert';

import '../../noyau/base.dart';
import '../../noyau/outils.dart';
import '../../noyau/session.dart';
import 'comptabilite.dart';

class LigneImport {
  final String journal, date, piece, compte, libelle;
  final int debit, credit;
  const LigneImport(this.journal, this.date, this.piece, this.compte, this.libelle, this.debit, this.credit);
}

class LectureSage {
  final List<LigneImport> lignes;
  final List<String> erreurs;
  const LectureSage(this.lignes, this.erreurs);

  /// Écritures regroupées par journal, date et pièce.
  Map<(String, String, String), List<LigneImport>> get ecritures {
    final r = <(String, String, String), List<LigneImport>>{};
    for (final l in lignes) {
      r.putIfAbsent((l.journal, l.date, l.piece), () => []).add(l);
    }
    return r;
  }

  List<String> desequilibrees() => [
        for (final e in ecritures.entries)
          if (e.value.fold<int>(0, (t, l) => t + l.debit - l.credit) != 0) '${e.key.$3} du ${dateFr(depuisIso(e.key.$2))}'
      ];
}

class ImportSage {
  static String _decoder(List<int> octets) {
    try {
      return utf8.decode(octets);
    } on FormatException {
      return latin1.decode(octets); // exports Sage sous Windows (ANSI)
    }
  }

  static String _norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[éèêë]'), 'e')
      .replaceAll(RegExp('[àâ]'), 'a')
      .replaceAll(RegExp('[ôö]'), 'o')
      .replaceAll(RegExp('[ûü]'), 'u')
      .replaceAll(RegExp('[^a-z0-9]'), '');

  static int _montant(String s) {
    var t = s.trim().replaceAll(RegExp(r'[\s ]'), '');
    if (t.isEmpty) return 0;
    // 1.234,50 ou 1,234.50 ou 1234,5 : on garde la partie entière (FCFA).
    final dernier = t.lastIndexOf(RegExp('[.,]'));
    if (dernier >= 0 && t.length - dernier <= 3) t = t.substring(0, dernier);
    return int.tryParse(t.replaceAll(RegExp('[^0-9-]'), '')) ?? 0;
  }

  static String? _date(String s) {
    final t = s.trim();
    var m = RegExp(r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{2,4})$').firstMatch(t);
    if (m != null) {
      var a = int.parse(m[3]!);
      if (a < 100) a += 2000;
      return '$a-${m[2]!.padLeft(2, '0')}-${m[1]!.padLeft(2, '0')}';
    }
    m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(t);
    if (m != null) return '${m[1]}-${m[2]}-${m[3]}';
    m = RegExp(r'^(\d{2})(\d{2})(\d{2,4})$').firstMatch(t); // JJMMAA (export Sage)
    if (m != null) {
      var a = int.parse(m[3]!);
      if (a < 100) a += 2000;
      return '$a-${m[2]}-${m[1]}';
    }
    return null;
  }

  static LectureSage lire(List<int> octets) {
    final texte = _decoder(octets);
    final rangs = const LineSplitter().convert(texte).where((l) => l.trim().isNotEmpty).toList();
    if (rangs.isEmpty) return const LectureSage([], ['Le fichier est vide.']);
    final sep = [';', '\t', ',', '|'].firstWhere((x) => rangs.first.contains(x), orElse: () => ';');
    List<String> couper(String l) => l.split(sep).map((x) => x.trim().replaceAll(RegExp(r'^"|"$'), '')).toList();
    final entete = couper(rangs.first).map(_norm).toList();
    int col(List<String> noms) => entete.indexWhere((h) => noms.any((n) => h.startsWith(n)));
    var idx = {
      'journal': col(['codejournal', 'journal', 'jnl', 'jo']),
      'date': col(['date', 'datepiece', 'dateecriture']),
      'piece': col(['numeropiece', 'npiece', 'piece', 'nopiece', 'reference']),
      'compte': col(['comptegeneral', 'numerocompte', 'ncompte', 'compte', 'cg']),
      'libelle': col(['libelle', 'intitule', 'designation']),
      'debit': col(['debit', 'montantdebit']),
      'credit': col(['credit', 'montantcredit']),
    };
    var debut = 1;
    if (idx['compte']! < 0 || idx['debit']! < 0 || idx['credit']! < 0) {
      // Sans ligne de titres : ordre habituel de l'export Sage.
      idx = {'journal': 0, 'date': 1, 'piece': 2, 'compte': 3, 'libelle': 4, 'debit': 5, 'credit': 6};
      debut = 0;
    }
    final lignes = <LigneImport>[];
    final erreurs = <String>[];
    for (var i = debut; i < rangs.length; i++) {
      final c = couper(rangs[i]);
      String v(String k) => idx[k]! >= 0 && idx[k]! < c.length ? c[idx[k]!] : '';
      final date = _date(v('date'));
      final compte = v('compte').replaceAll(RegExp(r'\s'), '');
      final d = _montant(v('debit')), cr = _montant(v('credit'));
      if (date == null || compte.isEmpty || (d == 0 && cr == 0)) {
        if (erreurs.length < 20) erreurs.add('Ligne ${i + 1} ignorée : ${rangs[i].length > 60 ? '${rangs[i].substring(0, 60)}…' : rangs[i]}');
        continue;
      }
      lignes.add(LigneImport(v('journal').toUpperCase(), date, v('piece'), compte, v('libelle'), d, cr));
    }
    return LectureSage(lignes, erreurs);
  }

  /// Compte du plan de la structure correspondant au compte Sage : identique,
  /// ou le plus long préfixe existant (ex. 401100 -> 4011).
  static String? compteLocal(Base b, String entite, String compte) {
    for (var n = compte.length; n >= 2; n--) {
      final c = compte.substring(0, n);
      if (b.valeur('SELECT 1 FROM comptes WHERE entite=? AND numero=? AND actif=1', [entite, c]) != null) return c;
    }
    return null;
  }

  /// Importe les écritures (chacune à sa date). Les comptes inconnus sont
  /// créés si [creerComptes], sinon l'écriture est signalée et ignorée.
  static (int, List<String>) importer(Session s, {required String entite, required LectureSage lecture, bool creerComptes = true}) {
    final b = s.base;
    var n = 0;
    final refus = <String>[];
    final journaux = {for (final j in b.lignes('SELECT code FROM journaux WHERE entite=?', [entite])) j['code'] as String};
    final ancienne = b.dateSaisie;
    try {
      for (final e in lecture.ecritures.entries) {
        final (journal, date, piece) = e.key;
        final total = e.value.fold<int>(0, (t, l) => t + l.debit - l.credit);
        if (total != 0) {
          refus.add('$piece du ${dateFr(depuisIso(date))} : déséquilibrée de ${fcfa(total)}');
          continue;
        }
        try {
          b.transaction(() {
            final lignes = <LigneSaisie>[];
            for (final l in e.value) {
              var c = b.valeur('SELECT 1 FROM comptes WHERE entite=? AND numero=? AND actif=1', [entite, l.compte]) != null ? l.compte : null;
              if (c == null && creerComptes && l.compte.length >= 3) {
                b.exec("INSERT OR IGNORE INTO comptes(entite, numero, libelle, origine) VALUES (?,?,?,'import Sage')",
                    [entite, l.compte, l.libelle.isEmpty ? 'Compte ${l.compte} (import Sage)' : l.libelle]);
                c = l.compte;
              }
              c ??= compteLocal(b, entite, l.compte);
              if (c == null) throw RegleMetier('compte ${l.compte} inconnu');
              lignes.add(LigneSaisie(c, debit: l.debit, credit: l.credit));
            }
            b.dateSaisie = date;
            Comptabilite.saisir(s,
                entite: entite,
                journal: journaux.contains(journal) ? journal : 'OD',
                libelle: 'Import Sage ${piece.isEmpty ? '' : 'pièce $piece'} ${e.value.first.libelle}'.trim(),
                lignes: lignes);
          });
          n++;
        } on RegleMetier catch (x) {
          refus.add('${piece.isEmpty ? 'écriture' : piece} du ${dateFr(depuisIso(date))} : ${x.message}');
        }
      }
    } finally {
      b.dateSaisie = ancienne;
    }
    return (n, refus);
  }
}
