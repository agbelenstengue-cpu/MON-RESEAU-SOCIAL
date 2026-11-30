/// Déclaration de tous les modules (un module par domaine du §6).
library;

import '../noyau/operations.dart';
import 'actes/actes.dart';
import 'cloture/cloture.dart';
import 'comptabilite/comptabilite.dart';
import 'depenses/accords.dart';
import 'depenses/depenses.dart';
import 'desintox/desintox.dart';
import 'dons/dons.dart';
import 'facturation/facturation.dart';
import 'hospitalisation/hospitalisation.dart';
import 'immobilisations/immobilisations.dart';
import 'kiosques/kiosques.dart';
import 'paie/paie.dart';
import 'patients/patients.dart';
import 'releves/releves.dart';
import 'stocks/stocks.dart';
import 'tresorerie/tresorerie.dart';

bool _fait = false;

/// À appeler une fois au démarrage (et avant toute synchronisation).
void initialiserModules() {
  if (_fait) return;
  _fait = true;
  Operations.initialiser();
  Patients.declarer();
  Tresorerie.declarer();
  Actes.declarer();
  Desintox.declarer();
  Dons.declarer();
  Cloture.declarer();
  Releves.declarer();
  Comptabilite.declarer();
  Stocks.declarer();
  Hospitalisation.declarer();
  Facturation.declarer();
  Paie.declarer();
  Immobilisations.declarer();
  Depenses.declarer();
  Accords.declarer();
  Kiosques.declarer();
}
