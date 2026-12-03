import 'package:dio/dio.dart';

import '../config/api_config.dart';
import '../domain/traceability.dart';
import 'http_client.dart';

Future<List<Batch>> getBatches() async {
  final res = await httpClient.get(ApiEndpoints.batches);
  final list = res.data as List? ?? [];
  return list.map((e) => Batch.fromJson(e as Map<String, dynamic>)).toList();
}

Future<List<TraceCertificate>> getCertificates() async {
  final res = await httpClient.get(ApiEndpoints.certificates);
  final list = res.data as List? ?? [];
  return list
      .map((e) => TraceCertificate.fromJson(e as Map<String, dynamic>))
      .toList();
}

Future<Batch> createBatch({
  required int pondId,
  required int initialQuantity,
  DateTime? sowingDate,
}) async {
  final res = await httpClient.post(ApiEndpoints.batches, data: {
    'pondId': pondId,
    'initialQuantity': initialQuantity,
    if (sowingDate != null) 'sowingDate': sowingDate.toUtc().toIso8601String(),
  });
  return Batch.fromJson(res.data as Map<String, dynamic>);
}

Future<Batch> registerHarvest(
  int batchId, {
  required double biomassKg,
  required int accumulatedMortality,
  required double harvestTemperature,
}) async {
  final res = await httpClient.post(ApiEndpoints.batchHarvest(batchId), data: {
    'biomassKg': biomassKg,
    'accumulatedMortality': accumulatedMortality,
    'harvestTemperature': harvestTemperature,
  });
  return Batch.fromJson(res.data as Map<String, dynamic>);
}

Future<TraceCertificate> issueCertificate(int batchId) async {
  final res = await httpClient.post(ApiEndpoints.batchCertificate(batchId));
  return TraceCertificate.fromJson(res.data as Map<String, dynamic>);
}

Future<TraceCertificate> retryAnchor(int certificateId) async {
  final res = await httpClient.post(ApiEndpoints.certificateRetry(certificateId));
  return TraceCertificate.fromJson(res.data as Map<String, dynamic>);
}

/// Public check of a certificate. It needs no session, so an expired token must
/// not end the session of whoever opens the link.
Future<VerificationResult> verifyCertificate(String publicCode) async {
  final res = await httpClient.get(
    ApiEndpoints.publicVerify(publicCode),
    options: Options(extra: {pendingEndpointKey: true}),
  );
  return VerificationResult.fromJson(res.data as Map<String, dynamic>);
}
