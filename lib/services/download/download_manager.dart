import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:dio/dio.dart';

class DownloadManager {
  final String url;
  final String path;
  // Per-track identity, independent of short-lived CDN signatures.
  final String? representation;
  final void Function(int, int)? onReceiveProgress;
  final void Function([Object? error]) onDone;
  final Dio _client;
  DownloadStatus _status = DownloadStatus.downloading;
  DownloadStatus get status => _status;
  int? _savedBytes;
  int? get savedBytes => _savedBytes;
  final _cancelToken = CancelToken();
  StreamIterator<List<int>>? _stream;
  Future<void>? _streamClosing;
  late final Future<void> task;

  DownloadManager({
    required this.url,
    required this.path,
    required this.onReceiveProgress,
    required this.onDone,
    this.representation,
    Dio? client,
  }) : _client = client ?? Request.http11Dio {
    task = _start();
  }

  Future<void> _start() async {
    try {
      await _download();
      _checkCancelled();
      _status = DownloadStatus.completed;
    } catch (error) {
      if (_status == DownloadStatus.downloading) {
        _status = DownloadStatus.failDownload;
      }
      try {
        _savedBytes = await File(path).length();
      } on FileSystemException {
        // Keep the last known progress if the storage was removed.
      }
      onDone(error);
      return;
    } finally {
      // Dio wraps the response stream; cancelling its listener alone does not
      // cancel the adapter subscription on early exits (including valid 416).
      _cancelToken.cancel();
    }
    onDone();
  }

  void _checkCancelled() {
    if (_cancelToken.cancelError case final error?) throw error;
  }

  static final _strongTag = RegExp(r'^"[\x21\x23-\x7E\x80-\xFF]*"$');

  Future<void> _download() async {
    final file = File(path);
    int received;
    try {
      received = await file.length();
    } on PathNotFoundException {
      await file.create(recursive: true);
      received = 0;
    }
    _savedBytes = received;
    final manifest = File('$path.resume');
    String? ifRange;
    int? previousTotal;
    bool resume = representation == null || received == 0;
    if (!resume) {
      try {
        final previous = jsonDecode(await manifest.readAsString());
        if (previous case {
          'track': final String track,
          'etag': final String? tag,
        }) {
          final size = previous['total'];
          resume =
              track == representation &&
              (tag == null || _strongTag.hasMatch(tag)) &&
              (size == null || (size is int && size >= received));
          if (resume) previousTotal = size as int?;
          if (resume) ifRange = tag;
        }
      } on FileSystemException {
        // No trustworthy track identity for a legacy partial: replace safely.
      } on FormatException {
        // A partial manifest must never authorize appending.
      }
    }
    while (true) {
      _checkCancelled();
      final next = await _downloadPart(
        file,
        manifest,
        received,
        resume,
        ifRange,
        previousTotal,
      );
      if (next == null) return;
      // A CDN may cap each open-ended range. Continue only from a verified,
      // strictly advancing endpoint with the same representation and total.
      received = next.offset;
      previousTotal = next.total;
      ifRange = next.validator;
      resume = true;
    }
  }

  Future<({int offset, int total, String? validator})?> _downloadPart(
    File file,
    File manifest,
    int received,
    bool resume,
    String? ifRange,
    int? previousTotal,
  ) async {
    final response = await _client.get<ResponseBody>(
      url.http2https,
      options: Options(
        headers: {
          'accept-encoding': 'identity',
          if (resume) 'range': 'bytes=$received-',
          'if-range': ?ifRange,
        },
        responseType: ResponseType.stream,
        validateStatus: (status) =>
            status == 200 || status == 206 || status == 416,
      ),
      cancelToken: _cancelToken,
    );
    final data = response.data!;
    final encoding = response.headers.value('content-encoding');
    final tag = response.headers.value('etag');
    final strongTag = tag != null && _strongTag.hasMatch(tag) ? tag : null;
    // RFC 9110 §13.1.5: a failed If-Range must ignore Range (full 200).
    // A 206 need not repeat representation headers. Reject explicit conflicts
    // and changes to known length even when the CDN omits the validator.
    if ((encoding != null && encoding.trim().toLowerCase() != 'identity') ||
        (response.statusCode != 200 &&
            (!resume || (ifRange != null && tag != null && tag != ifRange)))) {
      await data.stream.listen(null).cancel();
      throw const FormatException('Unexpected download representation');
    }
    final range = response.headers.value('content-range') ?? '';
    if (response.statusCode == 416) {
      await data.stream.listen(null).cancel();
      if (received == 0 ||
          range != 'bytes */$received' ||
          (previousTotal != null && previousTotal != received) ||
          await file.length() != received) {
        throw const FormatException('Invalid unsatisfied download range');
      }
      return null;
    }
    final int total;
    final int expectedEnd;
    final replace = response.statusCode == 200 && received > 0;
    if (response.statusCode == 200) {
      // The server ignored Range. Never append a whole file to a partial one.
      received = 0;
      expectedEnd = total = data.contentLength;
      if (range.isNotEmpty || total == 0 || (replace && total < 0)) {
        await data.stream.listen(null).cancel();
        throw const FormatException('Invalid full download response');
      }
    } else {
      final match = RegExp(r'^bytes (\d+)-(\d+)/(\d+)$').firstMatch(range);
      final last = match == null ? null : int.tryParse(match[2]!);
      final size = match == null ? null : int.tryParse(match[3]!);
      if (match == null ||
          int.tryParse(match[1]!) != received ||
          last == null ||
          size == null ||
          last < received ||
          last >= size) {
        await data.stream.listen(null).cancel();
        throw const FormatException('Unexpected download range');
      }
      total = size;
      expectedEnd = last + 1;
      final length = data.contentLength;
      if ((previousTotal != null && previousTotal != total) ||
          (length >= 0 && length != expectedEnd - received)) {
        await data.stream.listen(null).cancel();
        throw const FormatException('Conflicting download lengths');
      }
    }
    if (!_cancelToken.isCancelled) onReceiveProgress?.call(received, total);
    if (_cancelToken.isCancelled) {
      await data.stream.listen(null).cancel();
      _checkCancelled();
    }
    Future<void> saveIdentity() => manifest.writeAsString(
      jsonEncode({
        'track': representation,
        if (total >= 0) 'total': total,
        'etag': strongTag ?? (replace ? null : ifRange),
      }),
      flush: true,
    );
    File? staging;
    try {
      _streamClosing = null;
      final stream = _stream = StreamIterator<List<int>>(data.stream);
      RandomAccessFile? output;
      int? last;
      try {
        while (await stream.moveNext()) {
          _checkCancelled();
          final chunk = stream.current;
          if (chunk.isEmpty) continue;
          if (expectedEnd >= 0 && chunk.length > expectedEnd - received) {
            throw const FormatException('Download exceeds content length');
          }
          if (output == null) {
            if (replace) {
              final suffix = Random.secure().nextInt(1 << 32);
              staging = await File('$path.$suffix.part')
                  .create(exclusive: true);
            }
            if (!replace && await file.length() != received) {
              throw const FormatException(
                'Partial file changed during request',
              );
            }
            if (!replace && representation != null) await saveIdentity();
            output = await (staging ?? file).open(
              mode: received == 0
                  ? FileMode.writeOnly
                  : FileMode.writeOnlyAppend,
            );
          }
          _checkCancelled();
          await output.writeFrom(chunk);
          received += chunk.length;
          if (!replace) _savedBytes = received;
          _checkCancelled();
          final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
          if (last != now) {
            last = now;
            onReceiveProgress?.call(received, total);
          }
        }
        if (staging != null) await output!.flush();
      } finally {
        try {
          await output?.close();
        } finally {
          await (_streamClosing ??= _closeStream());
          _stream = null;
        }
      }
      if (received == 0 ||
          (expectedEnd >= 0 && received != expectedEnd) ||
          (staging == null && await file.length() != received)) {
        throw const FormatException('Incomplete download');
      }
      if (staging != null) {
        if (await staging.length() != total) {
          throw const FormatException('Incomplete replacement file');
        }
        // Invalidate before changing the bytes. A crash between the two
        // commits forces a full request rather than trusting stale metadata.
        _checkCancelled();
        if (representation != null && manifest.existsSync()) {
          manifest.deleteSync();
        }
        // Commit in one turn, on the same filesystem. Never unlink the old file.
        _checkCancelled();
        staging.renameSync(path);
        staging = null;
        _savedBytes = received;
        if (representation != null) await saveIdentity();
      }
      if (received < total) {
        return (
          offset: received,
          total: total,
          validator: strongTag ?? ifRange,
        );
      }
      return null;
    } finally {
      try {
        await staging?.delete();
      } on FileSystemException {
        // Do not hide the original write/rename error.
      }
    }
  }

  Future<void> _closeStream() async {
    await _stream?.cancel();
  }

  Future<void> cancel({required bool isDelete}) {
    if (_status == DownloadStatus.downloading) _status = DownloadStatus.pause;
    if (!_cancelToken.isCancelled) _cancelToken.cancel();
    if (_stream != null) {
      // Wake a stalled moveNext even if the transport ignores Dio cancellation.
      (_streamClosing ??= _closeStream()).ignore();
    }
    return task;
  }
}
