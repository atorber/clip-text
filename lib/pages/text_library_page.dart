import 'package:flutter/material.dart';
import '../services/storage_service.dart';
import '../models/transcript.dart';
import '../pages/transcribe_task_detail_page.dart';
import '../utils/colors.dart';

class TextLibraryPage extends StatefulWidget {
  const TextLibraryPage({super.key});

  @override
  State<TextLibraryPage> createState() => TextLibraryPageState();
}

class TextLibraryPageState extends State<TextLibraryPage> {
  List<Transcript> texts = [];
  Map<String, Map<String, String>> _cloudMeta = {};
  bool _loading = true;
  String _searchQuery = '';
  String _filter = '全部';
  final _searchController = TextEditingController();

  void refreshList() => _loadTexts();

  @override
  void initState() {
    super.initState();
    _loadTexts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadTexts() async {
    setState(() => _loading = true);
    final list = await StorageService.getAllTranscripts();
    final cloudMeta = await StorageService.getAllRecordingCloudMeta();
    setState(() {
      texts = list.map((e) => Transcript.fromMap(e)).toList().reversed.toList();
      _cloudMeta = cloudMeta;
      _loading = false;
    });
  }

  List<Transcript> get _filteredTexts {
    var list = texts;
    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.trim().toLowerCase();
      list = list.where((t) {
        final fileName = t.recordingId.split('/').last.toLowerCase();
        return fileName.contains(q) || t.text.toLowerCase().contains(q);
      }).toList();
    }
    switch (_filter) {
      case '已转录':
        list = list.where((t) => t.text.trim().isNotEmpty).toList();
        break;
      case '已同步':
        list = list.where((t) => _cloudMeta.containsKey(t.recordingId)).toList();
        break;
      case '草稿':
        list = list.where((t) => t.text.trim().isEmpty).toList();
        break;
    }
    return list;
  }

  String _formatDateTime(DateTime dt) {
    return "${dt.year.toString()}年"
        "${dt.month.toString().padLeft(2, '0')}月"
        "${dt.day.toString().padLeft(2, '0')}日 "
        "${dt.hour.toString().padLeft(2, '0')}:"
        "${dt.minute.toString().padLeft(2, '0')}";
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final filtered = _filteredTexts;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 24, right: 24, top: 24, bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '转写存档',
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontWeight: FontWeight.w800,
                  fontSize: 32,
                  color: AppColors.onSurface,
                  letterSpacing: -1.0,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 16),
                    Icon(Icons.search, color: AppColors.outline),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onChanged: (value) => setState(() => _searchQuery = value),
                        decoration: InputDecoration(
                          hintText: '搜索您的转写存档...',
                          hintStyle: TextStyle(color: AppColors.onSurfaceVariant.withAlpha(153)),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                        style: TextStyle(color: AppColors.onSurface, fontSize: 14),
                      ),
                    ),
                    if (_searchQuery.isNotEmpty)
                      IconButton(
                        icon: Icon(Icons.clear, size: 18, color: AppColors.onSurfaceVariant),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildFilterChip('全部'),
                    const SizedBox(width: 8),
                    _buildFilterChip('已转录'),
                    const SizedBox(width: 8),
                    _buildFilterChip('已同步'),
                    const SizedBox(width: 8),
                    _buildFilterChip('草稿'),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: texts.isEmpty
              ? ListView(
                  children: [
                    const SizedBox(height: 120),
                    Center(
                      child: Text(
                        '暂无转写存档，快去音频库转写录音吧~',
                        style: TextStyle(fontSize: 16, color: AppColors.onSurfaceVariant),
                      ),
                    ),
                  ],
                )
              : filtered.isEmpty
                  ? ListView(
                      children: [
                        const SizedBox(height: 120),
                        Center(
                          child: Text(
                            '没有匹配的转写记录',
                            style: TextStyle(fontSize: 16, color: AppColors.onSurfaceVariant),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(left: 24, right: 24, bottom: 100),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final t = filtered[index];
                        final isTranscribing = t.text.isEmpty;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withAlpha(10),
                                blurRadius: 16,
                                offset: const Offset(0, 8),
                              )
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                t.recordingId.split('/').last,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 18,
                                                  fontFamily: 'Manrope',
                                                  color: AppColors.onSurface,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: isTranscribing
                                                    ? AppColors.surfaceContainerHighest
                                                    : AppColors.primaryFixed,
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                isTranscribing ? '转换中' : '已转录',
                                                style: TextStyle(
                                                  color: isTranscribing
                                                      ? AppColors.onSurfaceVariant
                                                      : AppColors.onPrimaryFixedVariant,
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  letterSpacing: 1.0,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          _formatDateTime(t.createdAt.toLocal()),
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: AppColors.onSurfaceVariant,
                                            fontFamily: 'Inter',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: AppColors.primary,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppColors.primary.withAlpha(51),
                                          blurRadius: 12,
                                          offset: const Offset(0, 6),
                                        ),
                                      ],
                                    ),
                                    child: IconButton(
                                      icon: const Icon(Icons.play_arrow, color: Colors.white),
                                      tooltip: '播放原音频',
                                      onPressed: () => _openDetail(t, focusAudio: true),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Text(
                                t.text.length > 50
                                    ? '${t.text.substring(0, 50)}...'
                                    : (t.text.isNotEmpty ? t.text : '音频正在云端处理中，请稍后...'),
                                style: TextStyle(
                                  fontSize: 14,
                                  color: AppColors.onSurface.withAlpha(204),
                                  height: 1.5,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 16),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  IconButton(
                                    icon: Icon(Icons.delete_outline, color: AppColors.error, size: 22),
                                    tooltip: '删除',
                                    onPressed: () async {
                                      final confirm = await showDialog<bool>(
                                        context: context,
                                        builder: (context) => AlertDialog(
                                          title: const Text('确认删除'),
                                          content: const Text('确定要删除该转写文本吗？'),
                                          actions: [
                                            TextButton(
                                              onPressed: () => Navigator.pop(context, false),
                                              child: const Text('取消'),
                                            ),
                                            TextButton(
                                              onPressed: () => Navigator.pop(context, true),
                                              child: const Text('删除', style: TextStyle(color: Colors.red)),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (confirm == true) {
                                        await _deleteTranscript(t.id);
                                      }
                                    },
                                  ),
                                  const Spacer(),
                                  TextButton.icon(
                                    onPressed: () => _openDetail(t),
                                    icon: Icon(Icons.description, size: 16),
                                    label: Text('查看结果'),
                                    style: TextButton.styleFrom(
                                      foregroundColor: AppColors.primary,
                                      textStyle: const TextStyle(fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  if (t.text.trim().isNotEmpty) ...[
                                    const SizedBox(width: 8),
                                    ElevatedButton.icon(
                                      onPressed: () => _openDetail(t, startAiChat: true),
                                      icon: Icon(Icons.auto_awesome, size: 16, color: Colors.white),
                                      label: Text('AI 分析', style: TextStyle(color: Colors.white)),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.primary,
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(100),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Future<void> _openDetail(
    Transcript t, {
    bool startAiChat = false,
    bool focusAudio = false,
  }) async {
    if (t.orderId == null || t.orderId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(focusAudio ? '无 orderId，无法播放' : '无 orderId，无法查看')),
      );
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TranscribeTaskDetailPage(
          orderId: t.orderId!,
          autoStartAiChat: startAiChat,
        ),
      ),
    );
    await _loadTexts();
  }

  Widget _buildFilterChip(String label) {
    final isSelected = _filter == label;
    return GestureDetector(
      onTap: () => setState(() => _filter = label),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : AppColors.onSurfaceVariant,
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Future<void> _deleteTranscript(String id) async {
    await StorageService.deleteTranscriptById(id);
    await _loadTexts();
  }
}
