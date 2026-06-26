// lib/screens/workshop_page.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:near/services/achievement_service.dart';
import '../materials/app_data.dart';
import '../services/workshop_service.dart';
import '../widgets/phase_diagram_widget.dart';
import '../classes/station_user.dart';
import '../materials/inventory_dictionary.dart';

class WorkshopPage extends StatefulWidget {
  const WorkshopPage({super.key});

  @override
  State<WorkshopPage> createState() => _WorkshopPageState();
}

class _WorkshopPageState extends State<WorkshopPage> {
  int _getCurrentEnergy() {
    final user = AppData.stationUser;
    if (user == null) return 0;

    String today = DateFormat('yyyyMMdd').format(DateTime.now());
    String lastUpdated = user.energy['lastUpdated'] ?? '';

    if (lastUpdated != today) {
      AppData.stationUser = StationUser(
        uid: user.uid,
        userName: user.userName,
        imgUrl: user.imgUrl,
        coin: user.coin,
        notification: user.notification,
        energy: {'current': 100, 'lastUpdated': today},
      );
      return 100;
    }
    return user.energy['current'] ?? 100;
  }

  void _showRecipeDialog(int slotIndex) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF161816),
          title: const Text('選擇欲調和之配方', style: TextStyle(color: Colors.amber)),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: WorkshopService.recipes.length,
              itemBuilder: (context, index) {
                final recipe = WorkshopService.recipes[index];

                // 🌟 將所需材料轉換為中文顯示
                String requirements = recipe.requiredItems.entries
                    .map((e) {
                      final itemName = InventoryDictionary.get(e.key).nameZh;
                      return '$itemName x${e.value}';
                    })
                    .join(', ');

                return ListTile(
                  title: Text(
                    recipe.name,
                    style: const TextStyle(color: Colors.white),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4.0),
                    child: Text(
                      '所需材料: $requirements\n消耗: ${recipe.energyCostPerUnit}精力 / 單次耗時: ${recipe.hoursPerUnit}h',
                      style: const TextStyle(
                        color: Colors.white54,
                        height: 1.4,
                      ),
                    ),
                  ),
                  trailing: const Icon(
                    Icons.arrow_forward_ios,
                    color: Colors.amber,
                    size: 16,
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showCraftingConfigDialog(slotIndex, recipe);
                  },
                );
              },
            ),
          ),
        );
      },
    );
  }

  void _showCraftingConfigDialog(int slotIndex, WorkshopRecipe recipe) {
    int currentEnergy = _getCurrentEnergy();
    int maxQty = (currentEnergy ~/ recipe.energyCostPerUnit).clamp(0, 20);
    int qty = maxQty > 0 ? 1 : 0;

    double selectedT = 25.0;
    double selectedP = 100.0;
    bool isDeploying = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            int energyRequired = qty * recipe.energyCostPerUnit;
            int timeRequired = qty * recipe.hoursPerUnit;

            return Dialog(
              backgroundColor: const Color(0xFF161816),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20), // 稍微縮小外圍邊距
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 🌟 1. 將標題與數量並排顯示
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          recipe.name,
                          style: const TextStyle(
                            color: Colors.amber,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (maxQty > 0)
                          Text(
                            '數量: $qty',
                            style: const TextStyle(
                              color: Colors.cyanAccent,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    if (maxQty == 0)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          '警告：精力耗盡，請等待明日重置',
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'monospace',
                          ),
                          textAlign: TextAlign.center,
                        ),
                      )
                    else ...[
                      // 🌟 2. 壓縮 Slider 的垂直佔用空間
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 4.0,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 8.0,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 16.0,
                          ),
                        ),
                        child: Slider(
                          value: qty.toDouble(),
                          min: 1,
                          max: maxQty.toDouble(),
                          divisions: maxQty > 1 ? maxQty - 1 : 1,
                          activeColor: Colors.amber,
                          inactiveColor: Colors.white12,
                          onChanged: isDeploying
                              ? null
                              : (val) =>
                                    setDialogState(() => qty = val.toInt()),
                        ),
                      ),

                      // 🌟 3. 精簡資訊框：將材料與消耗用 Icon + Row 橫向排列
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black45,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // 材料行
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.inventory_2_outlined,
                                  size: 16,
                                  color: Colors.cyanAccent,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    recipe.requiredItems.entries
                                        .map((e) {
                                          final itemName =
                                              InventoryDictionary.get(
                                                e.key,
                                              ).nameZh;
                                          return '$itemName x${e.value * qty}';
                                        })
                                        .join(' , '),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            // 消耗行 (精力 / 時間 / 費用)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.battery_charging_full,
                                      size: 16,
                                      color: Colors.redAccent,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '$energyRequired/$currentEnergy',
                                      style: const TextStyle(
                                        color: Colors.redAccent,
                                        fontSize: 13,
                                        fontFamily: 'monospace',
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.schedule,
                                      size: 16,
                                      color: Colors.white54,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${timeRequired}h',
                                      style: const TextStyle(
                                        color: Colors.white54,
                                        fontSize: 13,
                                        fontFamily: 'monospace',
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.monetization_on,
                                      size: 16,
                                      color: Colors.amber,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${recipe.coinCost}',
                                      style: const TextStyle(
                                        color: Colors.amber,
                                        fontSize: 13,
                                        fontFamily: 'monospace',
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],

                    // 🌟 4. 移除多餘的 Divider，縮小標題間距
                    if (recipe.requiresPhaseDiagram) ...[
                      const SizedBox(height: 16),
                      const Text(
                        '儀器參數設定',
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                      const SizedBox(height: 8),
                      PhaseDiagramWidget(
                        onPointSelected: (t, p) {
                          selectedT = t;
                          selectedP = p;
                        },
                      ),
                    ],

                    const SizedBox(height: 20),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        if (!isDeploying)
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text(
                              '取消',
                              style: TextStyle(color: Colors.grey),
                            ),
                          ),
                        if (maxQty > 0)
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.amber,
                            ),
                            onPressed: isDeploying
                                ? null
                                : () async {
                                    setDialogState(() => isDeploying = true);
                                    try {
                                      await WorkshopService.startCrafting(
                                        slotIndex: slotIndex,
                                        recipe: recipe,
                                        quantity: qty,
                                        t: selectedT,
                                        p: selectedP,
                                      );
                                      if (mounted) {
                                        Navigator.pop(ctx);
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text('共鳴爐已啟動！'),
                                          ),
                                        );
                                      }
                                    } catch (e) {
                                      if (mounted) {
                                        setDialogState(
                                          () => isDeploying = false,
                                        );
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              e.toString().replaceAll(
                                                'Exception: ',
                                                '',
                                              ),
                                            ),
                                          ),
                                        );
                                      }
                                    }
                                  },
                            child: isDeploying
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      color: Colors.black,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text(
                                    '啟動',
                                    style: TextStyle(
                                      color: Colors.black,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = AppData.stationUser;
    if (user == null) return const Scaffold(body: Center(child: Text('請先登入')));
    final userId = user.uid;

    return Scaffold(
      backgroundColor: const Color(0xFF0F1113),
      appBar: AppBar(
        title: const Text(
          '個人工作坊',
          style: TextStyle(
            color: Colors.amber,
            fontFamily: 'monospace',
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: const Color(0xFF161816),
        iconTheme: const IconThemeData(color: Colors.amber),
      ),
      body: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StreamBuilder<DocumentSnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .doc(userId)
                  .snapshots(),
              builder: (context, userSnap) {
                int currentEnergy = 100;

                if (userSnap.hasData && userSnap.data!.exists) {
                  final userData =
                      userSnap.data!.data() as Map<String, dynamic>;
                  String today = DateFormat('yyyyMMdd').format(DateTime.now());
                  Map<String, dynamic>? energyData = userData['energy'];
                  String lastUpdated = energyData?['lastUpdated'] ?? '';

                  if (lastUpdated != today) {
                    currentEnergy = 100;
                    AppData.stationUser = StationUser(
                      uid: userData['uid'] ?? '',
                      userName: userData['userName'] ?? '匿名用戶',
                      imgUrl: userData['imgUrl'],
                      coin: userData['coin'] ?? 0,
                      notification: userData['notification'] ?? {'mail': false},
                      energy: {'current': 100, 'lastUpdated': today},
                    );
                  } else {
                    currentEnergy = energyData?['current'] ?? 100;
                    AppData.stationUser = StationUser.fromJson(userData);
                  }
                } else {
                  currentEnergy = _getCurrentEnergy();
                }

                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.5),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.battery_charging_full_rounded,
                        color: Colors.amber,
                        size: 28,
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '精力',
                            style: TextStyle(
                              color: Colors.white54,
                              fontSize: 10,
                              fontFamily: 'monospace',
                            ),
                          ),
                          Text(
                            '$currentEnergy / 100',
                            style: const TextStyle(
                              color: Colors.amber,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'monospace',
                              letterSpacing: 2,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 24),

            Expanded(
              child: StreamBuilder<DocumentSnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('users')
                    .doc(userId)
                    .collection('workshop')
                    .doc('slots')
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        '連線異常或權限不足：\n${snapshot.error}',
                        style: const TextStyle(color: Colors.redAccent),
                        textAlign: TextAlign.center,
                      ),
                    );
                  }

                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(
                      child: CircularProgressIndicator(color: Colors.amber),
                    );
                  }

                  final data =
                      snapshot.data?.data() as Map<String, dynamic>? ?? {};

                  return GridView.builder(
                    physics: const BouncingScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          crossAxisSpacing: 16,
                          mainAxisSpacing: 16,
                          childAspectRatio: 0.65,
                        ),
                    itemCount: 8,
                    itemBuilder: (context, index) {
                      final slotData = data[index.toString()];
                      return _WorkshopSlotUI(
                        slotData: slotData,
                        onTap: () {
                          if (slotData == null) {
                            _showRecipeDialog(index);
                          } else {
                            _harvestSlot(index, slotData);
                          }
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _harvestSlot(int index, Map<String, dynamic> slotData) async {
    try {
      final double t = slotData['t'] ?? 0.0;
      final double p = slotData['p'] ?? 0.0;
      final int qty = slotData['qty'] ?? 1;

      // 🌟 1. 改由配方決定產物
      final String recipeId = slotData['recipeId'] ?? 'process_lumen_sand';
      final recipe = WorkshopService.getRecipeById(recipeId);
      final String resultItemId = recipe != null
          ? recipe.getOutputItemId(t, p)
          : '[material]wasteland_slag';

      // 🌟 2. 執行收成
      await WorkshopService.harvestSlot(slotIndex: index, slotData: slotData);

      if (mounted) {
        if (resultItemId != '[material]wasteland_slag') {
          AchievementService.trackProgress(
            achievementId: 'process_lumen_sand_count',
            count: qty,
          );
        }

        final def = InventoryDictionary.get(resultItemId);

        showDialog(
          context: context,
          builder: (ctx) {
            return AlertDialog(
              backgroundColor: const Color(0xFF161816),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: const Text(
                '加工完成',
                style: TextStyle(
                  color: Colors.amber,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      color: const Color(0xFF262010),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.amberAccent),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.amber.withOpacity(0.2),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.asset(
                        def.imagePath,
                        fit: BoxFit.cover,
                        errorBuilder: (ctx, err, stack) => const Icon(
                          Icons.broken_image,
                          color: Colors.amber,
                          size: 48,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '獲得: ${def.nameZh} x$qty',
                    style: const TextStyle(
                      color: Colors.cyanAccent,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    def.nameEn,
                    style: const TextStyle(
                      color: Colors.white54,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
              actions: [
                Center(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.amber,
                      foregroundColor: Colors.black,
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text(
                      '確認收下',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceAll('Exception: ', ''))),
        );
      }
    }
  }
}

class _WorkshopSlotUI extends StatefulWidget {
  final Map<String, dynamic>? slotData;
  final VoidCallback onTap;

  const _WorkshopSlotUI({required this.slotData, required this.onTap});

  @override
  State<_WorkshopSlotUI> createState() => _WorkshopSlotUIState();
}

class _WorkshopSlotUIState extends State<_WorkshopSlotUI> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && widget.slotData != null) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.slotData == null) {
      return GestureDetector(
        onTap: widget.onTap,
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF1A1C1E),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white12, width: 2),
          ),
          child: const Center(
            child: Icon(Icons.add_rounded, color: Colors.white24, size: 56),
          ),
        ),
      );
    }

    final Timestamp startTs =
        widget.slotData!['startTime'] as Timestamp? ?? Timestamp.now();
    final int qty = widget.slotData!['qty'] ?? 1;
    final int hours = widget.slotData!['hoursPerUnit'] ?? 4;
    final DateTime finishTime = startTs.toDate().add(
      Duration(hours: qty * hours),
    );
    final now = DateTime.now();

    bool isFinished = now.isAfter(finishTime);
    Color themeColor = isFinished ? Colors.cyanAccent : Colors.orangeAccent;

    String status;
    if (isFinished) {
      status = '點擊收成';
    } else {
      Duration timeLeft = finishTime.difference(now);
      String twoDigits(int n) => n.toString().padLeft(2, "0");
      String h = twoDigits(timeLeft.inHours);
      String m = twoDigits(timeLeft.inMinutes.remainder(60));
      String s = twoDigits(timeLeft.inSeconds.remainder(60));
      status = '$h:$m:$s';
    }

    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF262010),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: themeColor.withOpacity(0.8), width: 2),
          boxShadow: isFinished
              ? [
                  BoxShadow(
                    color: Colors.cyanAccent.withOpacity(0.2),
                    blurRadius: 15,
                    spreadRadius: 2,
                  ),
                ]
              : [],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Expanded(
              child: Icon(Icons.science_rounded, color: themeColor, size: 48),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 6),
              color: themeColor.withOpacity(0.15),
              child: Text(
                status,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: themeColor,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
