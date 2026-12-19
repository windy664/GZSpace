import 'package:material_ui/material_ui.dart';

import 'core/app_controller.dart';
import 'ui/connect_page.dart';
import 'ui/home_page.dart';

void main() {
  runApp(GzSpaceApp(controller: AppController()));
}

class GzSpaceApp extends StatefulWidget {
  const GzSpaceApp({super.key, required this.controller});

  final AppController controller;

  @override
  State<GzSpaceApp> createState() => _GzSpaceAppState();
}

class _GzSpaceAppState extends State<GzSpaceApp> {
  @override
  void initState() {
    super.initState();
    widget.controller.bootstrap();
  }

  @override
  void dispose() {
    widget.controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF4C6FFF);
    return MaterialApp(
      title: 'GZSpace',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          if (widget.controller.booting) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          if (!widget.controller.connected) {
            return ConnectPage(controller: widget.controller);
          }
          return HomePage(controller: widget.controller);
        },
      ),
    );
  }
}
