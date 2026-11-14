import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

/// Loads a single map image with the same headers used for proxied tiles.
class HisabStaticMapImage extends StatefulWidget {
  final String url;
  final Map<String, String> headers;
  final WidgetBuilder fallbackBuilder;
  final http.Client? httpClient;

  const HisabStaticMapImage({
    super.key,
    required this.url,
    required this.headers,
    required this.fallbackBuilder,
    this.httpClient,
  });

  @override
  State<HisabStaticMapImage> createState() => _HisabStaticMapImageState();
}

class _HisabStaticMapImageState extends State<HisabStaticMapImage> {
  late final Future<http.Response> _load;

  @override
  void initState() {
    super.initState();
    _load = (widget.httpClient ?? http.Client()).get(
      Uri.parse(widget.url),
      headers: widget.headers,
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<http.Response>(
      future: _load,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return widget.fallbackBuilder(context);
        }
        if (!snapshot.hasData) {
          return const SizedBox.expand();
        }
        final response = snapshot.data!;
        if (response.statusCode < 200 ||
            response.statusCode >= 300 ||
            response.bodyBytes.isEmpty) {
          return widget.fallbackBuilder(context);
        }
        return Image.memory(
          response.bodyBytes,
          fit: BoxFit.cover,
          gaplessPlayback: true,
        );
      },
    );
  }
}
