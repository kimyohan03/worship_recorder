import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '예배 기록기',
      theme: ThemeData(
        primarySwatch: Colors.green,
        scaffoldBackgroundColor: const Color(0xFFF5F5F5),
      ),
      home: const MainScreen(),
    );
  }
}

// --- 1. 메인 화면 (기록 및 요약) ---
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  final stt.SpeechToText _speech = stt.SpeechToText();
  final ScrollController _scrollController = ScrollController();

  bool _isListening = false;
  String _totalResultText = "";
  String _partialText = "";

  @override
  void initState() {
    super.initState();
    _initSpeech();
  }

  void _initSpeech() async {
    await _speech.initialize(
      onError: (val) => _handleSpeechError(),
      onStatus: (val) => debugPrint('Status: $val'),
    );
  }

  // 💡 [최적화] 마이크 튕김이나 에러 발생 시 음성 인식 엔진 자동 부활
  void _handleSpeechError() {
    if (_isListening) {
      _startListening();
    }
  }

  void _startListening() async {
    bool available = await _speech.initialize();
    if (available) {
      setState(() => _isListening = true);
      _speech.listen(
        onResult: (val) {
          setState(() {
            _partialText = val.recognizedWords;
            if (val.finalResult) {
              _totalResultText += "$_partialText\n";
              _partialText = "";
            }
          });
          _scrollToBottom();
        },
        localeId: 'ko_KR',
      );
    }
  }

  void _stopListening() async {
    await _speech.stop();
    setState(() {
      _isListening = false;
      _partialText = "";
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('기록이 임시 보존되었습니다. 목록 이동 시 저장됩니다.')),
    );
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    String displayValues = _totalResultText + _partialText;

    return Scaffold(
      appBar: AppBar(title: const Text('예배 실시간 기록기')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // 📜 실시간 텍스트 누적 및 자동 스크롤 구역
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4)],
                ),
                child: SingleChildScrollView(
                  controller: _scrollController,
                  child: Text(
                    displayValues.isEmpty ? "여기에 음성 인식 내용이 실시간으로 누적됩니다.\n" : displayValues,
                    style: const TextStyle(fontSize: 16, height: 1.5),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            // 🔘 제어 버튼들
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isListening ? _stopListening : _startListening,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isListening ? Colors.redAccent : Colors.green,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: Text(_isListening ? '예배 기록 중지' : '예배 기록 시작', style: const TextStyle(color: Colors.white)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      if (_isListening) _stopListening();

                      final textToSend = _totalResultText;
                      setState(() {
                        _totalResultText = "";
                      });

                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => ListScreen(receivedText: textToSend)),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blueGrey,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: const Text('나의 기록 목록', style: const TextStyle(color: Colors.white)),
                  ),
                ),
              ],
            )
          ],
        ),
      ),
    );
  }
}

// --- 2. 과거 기록 목록 화면 ---
class ListScreen extends StatefulWidget {
  final String? receivedText;
  const ListScreen({super.key, this.receivedText});

  @override
  State<ListScreen> createState() => _ListScreenState();
}

class _ListScreenState extends State<ListScreen> {
  List<String> _recordList = [];

  @override
  void initState() {
    super.initState();
    _loadAndSaveRecords();
  }

  void _loadAndSaveRecords() async {
    final prefs = await SharedPreferences.getInstance();
    List<String> saved = prefs.getStringList('all_records') ?? [];

    if (widget.receivedText != null && widget.receivedText!.trim().isNotEmpty) {
      final String currentDate = DateTime.now().toString().substring(0, 16);
      final String formattedRecord = "📌 $currentDate 예배 기록 요약\n\n${widget.receivedText}";

      if (!saved.contains(formattedRecord)) {
        saved.insert(0, formattedRecord);
        await prefs.setStringList('all_records', saved);
      }
    }

    setState(() {
      _recordList = saved;
    });
  }

  void _deleteRecord(int index) async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _recordList.removeAt(index);
    });
    await prefs.setStringList('all_records', _recordList);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('기록이 저장소에서 영구 삭제되었습니다.')),
      );
    }
  }

  // 💡 [연동] 특정 패키지(앱)를 강제 가동시키거나 마켓 링크로 이동시키는 함수
  void _openExternalApp(String androidPackage, String iOSScheme, String textToShare) async {
    final encodedText = Uri.encodeComponent(textToShare);
    // 아이패드 환경이면 고유 URL Scheme 주소를 쓰고, 안드로이드면 패키지 매니저 연동 형식을 취함
    final String urlStr = Theme.of(context).platform == TargetPlatform.iOS
        ? "$iOSScheme://import?data=$encodedText"
        : "intent:#Intent;component=$androidPackage;S.clipboardtext=$encodedText;end";

    final Uri url = Uri.parse(urlStr);
    if (await canLaunchUrl(url)) {
      await launchUrl(url);
    } else {
      final webUrl = Theme.of(context).platform == TargetPlatform.iOS
          ? Uri.parse("https://apps.apple.com/")
          : Uri.parse("https://play.google.com/store/apps/details?id=$androidPackage");
      await launchUrl(webUrl);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('과거 예배 기록 목록')),
      body: _recordList.isEmpty
          ? const Center(child: Text('저장된 과거 예배 기록이 없습니다.', style: TextStyle(fontSize: 16)))
          : ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _recordList.Size,
        itemBuilder: (context, index) {
          final recordText = _recordList[index];
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            elevation: 3,
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(recordText, style: const TextStyle(fontSize: 15, height: 1.4)),
                  const SizedBox(height: 12),
                  // 🔘 카드별 하단 버튼 4남매 (가로 정렬)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildCardButton('공유', Colors.grey, () => Share.share(recordText)),
                      _buildCardButton('삼성노트', Colors.orangeAccent, () => _openExternalApp('com.samsung.android.app.notes', 'samsungnotes', recordText)),
                      _buildCardButton('굿노트', Colors.blueAccent, () => _openExternalApp('com.timebase.goodnotes', 'goodnotes5', recordText)),
                      _buildCardButton('삭제', Colors.redAccent, () => _deleteRecord(index)),
                    ],
                  )
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCardButton(String label, Color color, VoidCallback onPressed) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2.0),
        child: ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: color,
            padding: const EdgeInsets.symmetric(vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
          ),
          onPressed: onPressed,
          child: Text(label, style: const TextStyle(fontSize: 11, color: Colors.white)),
        ),
      ),
    );
  }
}