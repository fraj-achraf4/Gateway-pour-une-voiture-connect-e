import 'package:flutter/material.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'dart:convert';
import 'dart:async';
import 'dart:io';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Voiture Connectée',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
          brightness: Brightness.dark,
          surface: const Color(0xFF1a1a2e),
        ),
        scaffoldBackgroundColor: const Color(0xFF1a1a2e),
        useMaterial3: true,
        cardTheme: CardThemeData(
          color: const Color(0xFF16213e),
          elevation: 8,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      ),
      home: const CarControlPage(),
    );
  }
}

class CarControlPage extends StatefulWidget {
  const CarControlPage({super.key});

  @override
  State<CarControlPage> createState() => _CarControlPageState();
}

class _CarControlPageState extends State<CarControlPage>
    with TickerProviderStateMixin {
  // Configuration MQTT
  static const String broker =
      '************.s1.eu.hivemq.cloud';
  static const int port = 8883;
  static const String username = '********';
  static const String password = '************';

  // Topics
  static const String topicTemp = 'voiture/temperature';
  static const String topicLeds = 'voiture/leds';
  static const String topicCmd = 'voiture/commande';

  MqttServerClient? client;
  bool isConnected = false;
  String connectionText = "Connexion en cours...";
  String? errorMessage;

  // États des LEDs
  bool fan1Active = false;
  bool fan2Active = false;
  bool fan3Active = false;
  bool acActive = false;

  // Température
  int temperature = 20;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _setupAnimations();
    _connectToMQTT();
  }

  void _setupAnimations() {
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  Future<void> _connectToMQTT() async {
    setState(() {
      connectionText = "Connexion en cours...";
      errorMessage = null;
    });

    try {
      final clientId = 'flutter_${DateTime.now().millisecondsSinceEpoch}';
      client = MqttServerClient.withPort(broker, clientId, port);

      client!.logging(on: true);
      client!.keepAlivePeriod = 60;
      client!.autoReconnect = true;
      client!.secure = true;

      final context = SecurityContext.defaultContext;
      client!.securityContext = context;
      client!.onBadCertificate = (dynamic certificate) => true;

      client!.onConnected = _onConnected;
      client!.onDisconnected = _onDisconnected;
      client!.onSubscribed = (String topic) {
        debugPrint('✅ Abonné à: $topic');
      };

      final connMessage = MqttConnectMessage()
          .authenticateAs(username, password)
          .withClientIdentifier(clientId)
          .withWillTopic('voiture/status')
          .withWillMessage('Mobile disconnected')
          .startClean()
          .withWillQos(MqttQos.atLeastOnce)
          .keepAliveFor(60);

      client!.connectionMessage = connMessage;

      debugPrint('🔄 Tentative de connexion à $broker:$port');
      debugPrint('👤 Utilisateur: $username');

      await client!
          .connect(username, password)
          .timeout(
            const Duration(seconds: 10),
            onTimeout: () {
              debugPrint('⏱️ Timeout de connexion');
              throw TimeoutException('Connexion timeout');
            },
          );

      if (client!.connectionStatus!.state == MqttConnectionState.connected) {
        debugPrint('✅ Connexion réussie!');
      } else {
        debugPrint('❌ Échec: ${client!.connectionStatus}');
        throw Exception('Connexion échouée: ${client!.connectionStatus}');
      }
    } catch (e) {
      debugPrint('❌ ERREUR DE CONNEXION: $e');
      setState(() {
        isConnected = false;
        connectionText = "Échec de connexion";
        errorMessage = e.toString();
      });
      client?.disconnect();

      Future.delayed(const Duration(seconds: 5), () {
        if (mounted && !isConnected) {
          _connectToMQTT();
        }
      });
    }
  }

  void _onConnected() {
    debugPrint('✅ MQTT Connecté avec succès');

    setState(() {
      isConnected = true;
      connectionText = "Connecté au Cloud";
      errorMessage = null;
    });

    client!.subscribe(topicTemp, MqttQos.atLeastOnce);
    client!.subscribe(topicLeds, MqttQos.atLeastOnce);

    debugPrint('📡 Abonnement aux topics: $topicTemp, $topicLeds');

    client!.updates!.listen((List<MqttReceivedMessage<MqttMessage?>> messages) {
      final recMess = messages[0].payload as MqttPublishMessage;
      final content = MqttPublishPayload.bytesToStringAsString(
        recMess.payload.message,
      );

      debugPrint('📨 Message reçu sur ${messages[0].topic}: $content');

      if (messages[0].topic == topicTemp) {
        final temp = int.tryParse(content.trim());
        if (temp != null) {
          setState(() {
            temperature = temp;
          });
          debugPrint('🌡️ Température mise à jour: $temperature°C');
        }
      } else if (messages[0].topic == topicLeds) {
        try {
          final data = json.decode(content);
          if (data['l'] != null) {
            final List<dynamic> leds = data['l'];
            if (leds.length >= 4) {
              setState(() {
                fan3Active = leds[0] == 1;
                fan2Active = leds[1] == 1;
                fan1Active = leds[2] == 1;
                acActive = leds[3] == 1;
              });
              debugPrint(
                '💡 LEDs: V=$fan3Active O=$fan2Active R=$fan1Active B=$acActive',
              );
            }
          }
        } catch (e) {
          debugPrint('❌ Erreur parsing JSON: $e');
        }
      }
    });
  }

  void _onDisconnected() {
    debugPrint('❌ MQTT Déconnecté');
    setState(() {
      isConnected = false;
      connectionText = "Déconnecté";
    });
  }

  void _sendCommand(int action, int state) {
    if (!isConnected || client == null) {
      debugPrint('⚠️ Impossible d\'envoyer: pas connecté');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Non connecté au serveur'),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    try {
      final builder = MqttClientPayloadBuilder();
      builder.addString('$action $state');
      client!.publishMessage(topicCmd, MqttQos.atLeastOnce, builder.payload!);
      debugPrint('📤 Commande envoyée: $action $state');

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Commande envoyée: Action $action'),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 1),
        ),
      );
    } catch (e) {
      debugPrint('❌ Erreur envoi: $e');
    }
  }

  void _deactivateAllFans() {
    if (fan1Active) {
      setState(() => fan1Active = false);
      _sendCommand(1, 0);
    }
    if (fan2Active) {
      setState(() => fan2Active = false);
      _sendCommand(2, 0);
    }
    if (fan3Active) {
      setState(() => fan3Active = false);
      _sendCommand(3, 0);
    }
  }

  void _toggleFan1() {
    if (!acActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Veuillez activer la climatisation (A/C) d\'abord'),
          backgroundColor: Colors.orange,
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    // Si on active cette vitesse, désactiver les autres
    if (!fan1Active) {
      _deactivateAllFans();
      setState(() => fan1Active = true);
      _sendCommand(1, 1);
    } else {
      // Si on désactive cette vitesse
      setState(() => fan1Active = false);
      _sendCommand(1, 0);
    }
  }

  void _toggleFan2() {
    if (!acActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Veuillez activer la climatisation (A/C) d\'abord'),
          backgroundColor: Colors.orange,
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    // Si on active cette vitesse, désactiver les autres
    if (!fan2Active) {
      _deactivateAllFans();
      setState(() => fan2Active = true);
      _sendCommand(2, 1);
    } else {
      // Si on désactive cette vitesse
      setState(() => fan2Active = false);
      _sendCommand(2, 0);
    }
  }

  void _toggleFan3() {
    if (!acActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Veuillez activer la climatisation (A/C) d\'abord'),
          backgroundColor: Colors.orange,
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    // Si on active cette vitesse, désactiver les autres
    if (!fan3Active) {
      _deactivateAllFans();
      setState(() => fan3Active = true);
      _sendCommand(3, 1);
    } else {
      // Si on désactive cette vitesse
      setState(() => fan3Active = false);
      _sendCommand(3, 0);
    }
  }

  void _toggleAC() {
    if (acActive) {
      // A/C va être désactivé, donc on éteint tous les ventilateurs
      _deactivateAllFans();
    }

    setState(() => acActive = !acActive);
    _sendCommand(4, acActive ? 1 : 0);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    client?.disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              expandedHeight: 120,
              floating: false,
              pinned: true,
              backgroundColor: const Color(0xFF0f3460),
              flexibleSpace: FlexibleSpaceBar(
                title: const Text(
                  '🚗 Voiture Connectée',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                background: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF0f3460), Color(0xFF16213e)],
                    ),
                  ),
                ),
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: () {
                    client?.disconnect();
                    _connectToMQTT();
                  },
                  tooltip: 'Reconnecter',
                ),
              ],
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    _buildConnectionStatus(),
                    if (errorMessage != null) ...[
                      const SizedBox(height: 12),
                      _buildErrorMessage(),
                    ],
                    const SizedBox(height: 24),
                    _buildTemperatureCard(),
                    const SizedBox(height: 24),
                    _buildClimateControls(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConnectionStatus() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: isConnected
            ? Colors.green.withValues(alpha: 0.2)
            : Colors.red.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
          color: isConnected ? Colors.green : Colors.red,
          width: 2,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: isConnected ? Colors.green : Colors.red,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: (isConnected ? Colors.green : Colors.red).withValues(
                    alpha: 0.5,
                  ),
                  blurRadius: 8,
                  spreadRadius: 2,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            connectionText,
            style: TextStyle(
              color: isConnected ? Colors.green : Colors.red,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorMessage() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              errorMessage!,
              style: const TextStyle(color: Colors.red, fontSize: 12),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTemperatureCard() {
    return Card(
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF16213e), Color(0xFF0f3460)],
          ),
        ),
        child: Column(
          children: [
            const Text(
              'Température Habitacle',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                color: Colors.white70,
              ),
            ),
            const SizedBox(height: 16),
            ScaleTransition(
              scale: _pulseAnimation,
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Colors.orange.withValues(alpha: 0.3),
                      Colors.deepOrange.withValues(alpha: 0.1),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Center(
                  child: Text(
                    '$temperature°C',
                    style: const TextStyle(
                      fontSize: 48,
                      fontWeight: FontWeight.bold,
                      color: Colors.orange,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildClimateControls() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 8, bottom: 16),
          child: Text(
            'Contrôles Climatisation',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.ac_unit, color: Colors.blue[300]),
                    const SizedBox(width: 12),
                    const Text(
                      'Climatisation',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                _buildFanButton(
                  'A/C',
                  Icons.ac_unit,
                  Colors.blue,
                  acActive,
                  _toggleAC,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.air, color: Colors.blue[300]),
                    const SizedBox(width: 12),
                    const Text(
                      'Ventilation',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                _buildFanButton(
                  'Vitesse 1',
                  Icons.filter_1,
                  Colors.red,
                  fan1Active,
                  _toggleFan1,
                ),
                const SizedBox(height: 12),
                _buildFanButton(
                  'Vitesse 2',
                  Icons.filter_2,
                  Colors.orange,
                  fan2Active,
                  _toggleFan2,
                ),
                const SizedBox(height: 12),
                _buildFanButton(
                  'Vitesse 3',
                  Icons.filter_3,
                  Colors.green,
                  fan3Active,
                  _toggleFan3,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFanButton(
    String label,
    IconData icon,
    Color color,
    bool isActive,
    VoidCallback onTap,
  ) {
    bool isFanButton = label.contains('Vitesse');
    bool isDisabled = isFanButton && !acActive;

    return InkWell(
      onTap: isDisabled ? null : onTap,
      borderRadius: BorderRadius.circular(15),
      child: Opacity(
        opacity: isDisabled ? 0.4 : 1.0,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            color: isActive ? color.withValues(alpha: 0.3) : Colors.transparent,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: isDisabled
                  ? Colors.grey[800]!
                  : (isActive ? color : Colors.grey[700]!),
              width: 2,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isActive
                      ? color.withValues(alpha: 0.3)
                      : Colors.grey[800],
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  color: isDisabled
                      ? Colors.grey[700]
                      : (isActive ? color : Colors.grey[400]),
                  size: 28,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: isDisabled
                            ? Colors.grey[700]
                            : (isActive ? color : Colors.grey[400]),
                      ),
                    ),
                    if (isDisabled)
                      Text(
                        'A/C requis',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isActive ? color : Colors.grey[800],
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isActive ? 'ON' : 'OFF',
                  style: TextStyle(
                    color: isActive ? Colors.white : Colors.grey[400],
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
