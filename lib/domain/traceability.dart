import 'server_time.dart';

enum BatchStatus {
  active('ACTIVE'),
  harvested('HARVESTED'),
  certified('CERTIFIED');

  final String apiValue;
  const BatchStatus(this.apiValue);

  static BatchStatus fromApi(String? value) => values.firstWhere(
      (status) => status.apiValue == value,
      orElse: () => BatchStatus.active);
}

/// Fish sown together in one pond, from sowing to harvest.
class Batch {
  final int id;
  final int pondId;
  final String pondName;
  final String species;
  final BatchStatus status;
  final String sowingDate;
  final int initialQuantity;
  final String? harvestedAt;
  final double? biomassKg;
  final int? accumulatedMortality;
  final double? harvestTemperature;
  final String? certificatePublicCode;

  const Batch({
    required this.id,
    required this.pondId,
    required this.pondName,
    required this.species,
    required this.status,
    required this.sowingDate,
    required this.initialQuantity,
    this.harvestedAt,
    this.biomassKg,
    this.accumulatedMortality,
    this.harvestTemperature,
    this.certificatePublicCode,
  });

  String get code => 'LOT-$id';

  factory Batch.fromJson(Map<String, dynamic> j) => Batch(
        id: (j['id'] as num).toInt(),
        pondId: (j['pondId'] as num?)?.toInt() ?? 0,
        pondName: j['pondName']?.toString() ?? '',
        species: j['species']?.toString() ?? '',
        status: BatchStatus.fromApi(j['status']?.toString()),
        sowingDate: asUtcTimestamp(j['sowingDate']?.toString() ?? ''),
        initialQuantity: (j['initialQuantity'] as num?)?.toInt() ?? 0,
        harvestedAt: j['harvestedAt'] == null
            ? null
            : asUtcTimestamp(j['harvestedAt'].toString()),
        biomassKg: (j['biomassKg'] as num?)?.toDouble(),
        accumulatedMortality: (j['accumulatedMortality'] as num?)?.toInt(),
        harvestTemperature: (j['harvestTemperature'] as num?)?.toDouble(),
        certificatePublicCode: j['certificatePublicCode']?.toString(),
      );
}

/// State of the proof written in the blockchain.
enum AnchorState {
  pending('PENDING'),
  confirmed('CONFIRMED'),
  failed('FAILED');

  final String apiValue;
  const AnchorState(this.apiValue);

  static AnchorState fromApi(String? value) => values.firstWhere(
      (state) => state.apiValue == value,
      orElse: () => AnchorState.pending);
}

/// Certificate of a harvested batch, as the administrator sees it.
class TraceCertificate {
  final int id;
  final int batchId;
  final String publicCode;
  final String contentHash;
  final String issuedAt;
  final AnchorState anchorState;
  final String? txHash;
  final String? network;

  const TraceCertificate({
    required this.id,
    required this.batchId,
    required this.publicCode,
    required this.contentHash,
    required this.issuedAt,
    required this.anchorState,
    this.txHash,
    this.network,
  });

  factory TraceCertificate.fromJson(Map<String, dynamic> j) => TraceCertificate(
        id: (j['id'] as num).toInt(),
        batchId: (j['batchId'] as num?)?.toInt() ?? 0,
        publicCode: j['publicCode']?.toString() ?? '',
        contentHash: j['contentHash']?.toString() ?? '',
        issuedAt: asUtcTimestamp(j['issuedAt']?.toString() ?? ''),
        anchorState: AnchorState.fromApi(j['anchorStatus']?.toString()),
        txHash: j['txHash']?.toString(),
        network: j['network']?.toString(),
      );
}

/// What a public check of a certificate concluded.
enum VerificationStatus {
  /// Content intact and its fingerprint is in the blockchain.
  verified('VERIFIED'),

  /// Content intact; the proof is not in the blockchain yet.
  pendingAnchor('PENDING_ANCHOR'),

  /// The content does not match its fingerprint.
  altered('ALTERED'),

  /// The fingerprint is not registered in the blockchain.
  notOnChain('NOT_ON_CHAIN'),

  /// The blockchain could not be consulted; nothing can be affirmed.
  chainUnavailable('CHAIN_UNAVAILABLE');

  final String apiValue;
  const VerificationStatus(this.apiValue);

  /// An unknown value is treated as unavailable so the page never claims a
  /// verification the server did not make.
  static VerificationStatus fromApi(String? value) => values.firstWhere(
      (status) => status.apiValue == value,
      orElse: () => VerificationStatus.chainUnavailable);
}

class VerificationResult {
  final VerificationStatus status;
  final bool integrityOk;
  final String issuedAt;
  final String contentHash;
  final String? network;
  final String? txHash;
  final int? blockNumber;
  final String? contractAddress;
  final String? explorerUrl;
  final Map<String, dynamic> content;

  const VerificationResult({
    required this.status,
    required this.integrityOk,
    required this.issuedAt,
    required this.contentHash,
    required this.content,
    this.network,
    this.txHash,
    this.blockNumber,
    this.contractAddress,
    this.explorerUrl,
  });

  Map<String, dynamic> get batch => _section('batch');
  Map<String, dynamic> get farm => _section('farm');
  Map<String, dynamic> get waterQuality => _section('waterQuality');

  Map<String, dynamic> _section(String key) {
    final value = content[key];
    return value is Map ? Map<String, dynamic>.from(value) : const {};
  }

  factory VerificationResult.fromJson(Map<String, dynamic> j) {
    final anchor = j['anchor'] is Map
        ? Map<String, dynamic>.from(j['anchor'] as Map)
        : const <String, dynamic>{};
    return VerificationResult(
      status: VerificationStatus.fromApi(j['status']?.toString()),
      integrityOk: j['integrityOk'] == true,
      issuedAt: asUtcTimestamp(j['issuedAt']?.toString() ?? ''),
      contentHash: j['contentHash']?.toString() ?? '',
      network: anchor['network']?.toString(),
      txHash: anchor['txHash']?.toString(),
      blockNumber: (anchor['blockNumber'] as num?)?.toInt(),
      contractAddress: anchor['contractAddress']?.toString(),
      explorerUrl: anchor['explorerUrl']?.toString(),
      content: j['content'] is Map
          ? Map<String, dynamic>.from(j['content'] as Map)
          : const {},
    );
  }
}
