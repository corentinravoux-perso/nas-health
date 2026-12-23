import 'dart:io';
import 'dart:typed_data';

/// Six bytes at FF, then the MAC address sixteen times.
Uint8List magicPacket(String mac) {
  final bytes = [for (final p in mac.split(RegExp('[:-]'))) int.parse(p, radix: 16)];
  if (bytes.length != 6) throw FormatException('Not a MAC address', mac);
  return Uint8List.fromList([for (var i = 0; i < 6; i++) 0xff, for (var i = 0; i < 16; i++) ...bytes]);
}

/// Sends one magic packet to the whole /24 of [host].
Future<void> sendWake(String mac, String host, {int port = 9}) async {
  final packet = magicPacket(mac);
  final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  try {
    // Without this, send() drops the packet and only returns 0.
    socket.broadcastEnabled = true;
    if (socket.send(packet, InternetAddress('${_net(host)}.255'), port) != packet.length) {
      throw const SocketException('The wake signal was not sent');
    }
  } finally {
    socket.close();
  }
}

/// Whether this device has an address in the same /24 as [host].
Future<bool> onSameNetwork(String host) async {
  final interfaces =
      await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: true);
  return interfaces.any((i) => i.addresses.any((a) => _net(a.address) == _net(host)));
}

String _net(String ipv4) => ipv4.substring(0, ipv4.lastIndexOf('.'));
