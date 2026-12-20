import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'audit_service.dart';
import 'providers.dart';

final auditServiceProvider = Provider(
  (ref) => AuditService(ref.watch(databaseProvider)),
);
