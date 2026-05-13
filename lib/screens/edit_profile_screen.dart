import 'package:absensi_mobile/config/app_config.dart';
import 'package:absensi_mobile/services/auth_service.dart';
import 'package:absensi_mobile/widgets/profile_photo.dart';
import 'package:flutter/material.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

class EditProfilePage extends StatefulWidget {
  final Map<String, String> data;

  const EditProfilePage({super.key, required this.data});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage>
    with SingleTickerProviderStateMixin {
  late TextEditingController nameController;
  late TextEditingController nimController;
  late TextEditingController prodiController;
  late TextEditingController majorController;
  late TextEditingController campusController;
  late TextEditingController emailController;

  File? imageFile;
  final picker = ImagePicker();
  String? photoPath;

  String gender = "Female";
  bool isSaving = false;
  late final AuthService _authService;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _authService = AuthService(
      baseUrl: AppConfig.baseUrl,
      fallbackBaseUrls: AppConfig.fallbackBaseUrls,
    );
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    )..forward();
    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOut,
    );
    _scaleAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutBack),
    );

    nameController = TextEditingController(
      text: _initialValue(widget.data["name"]),
    );
    nimController = TextEditingController(
      text: _initialValue(widget.data["nim"]),
    );
    prodiController = TextEditingController(
      text: _initialValue(widget.data["prodi"]),
    );
    majorController = TextEditingController(
      text: _initialValue(widget.data["major"]),
    );
    campusController = TextEditingController(
      text: _initialValue(widget.data["campus"]),
    );
    emailController = TextEditingController(
      text: _initialValue(widget.data["email"]),
    );
    gender = ["Male", "Female"].contains(widget.data["gender"])
        ? widget.data["gender"]!
        : "Female";

    loadImage();
  }

  @override
  void dispose() {
    nameController.dispose();
    nimController.dispose();
    prodiController.dispose();
    majorController.dispose();
    campusController.dispose();
    emailController.dispose();
    _animationController.dispose();
    _authService.dispose();
    super.dispose();
  }

  ///LOAD FOTO DARI STORAGE
  Future<void> loadImage() async {
    final prefs = await SharedPreferences.getInstance();

    final email = prefs.getString("email") ?? "";

    final localPath = prefs.getString("photo_local_$email");
    final url = prefs.getString("photo_url_$email") ?? prefs.getString("photo");

    if (!mounted) return;
    if (localPath != null &&
        localPath.isNotEmpty &&
        File(localPath).existsSync()) {
      setState(() {
        imageFile = File(localPath);
        photoPath = null;
      });
    } else if (url != null && url.isNotEmpty) {
      setState(() {
        imageFile = null;
        photoPath = AppConfig.resolveImageUrl(
          url,
          apiBaseUrl: prefs.getString("api_base_url"),
        );
      });
    } else {
      setState(() {
        imageFile = null;
        photoPath = null;
      });
    }
  }

  ///PICK IMAGE
  Future<void> pickImage() async {
    final picked = await picker.pickImage(source: ImageSource.gallery);

    if (picked != null) {
      setState(() {
        imageFile = File(picked.path);
      });
    }
  }

  ///SAVE DATA + FOTO
  Future<void> saveData() async {
    if (isSaving) return;

    final name = nameController.text.trim();
    final nim = nimController.text.trim();
    final prodi = prodiController.text.trim();
    final major = majorController.text.trim();
    final campus = campusController.text.trim();

    if ([name, nim, prodi, major, campus].any((value) => value.isEmpty)) {
      _showSnackBar(
        "Please complete all required profile fields",
        Colors.orange,
      );
      return;
    }

    setState(() => isSaving = true);

    try {
      await _authService.updateProfile(
        name: name,
        studentId: nim,
        studyProgram: prodi,
        major: major,
        institutionName: campus,
        gender: gender,
        avatarPath: imageFile?.path,
      );

      if (!mounted) return;
      _showSnackBar("Profile successfully updated", Colors.green);
      Navigator.pop(context, true);
    } on AuthException catch (e) {
      if (!mounted) return;
      _showSnackBar(e.message, Colors.red);
    } catch (_) {
      if (!mounted) return;
      _showSnackBar("Profile update failed. Please try again.", Colors.red);
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  String _initialValue(String? value) {
    final text = value?.trim() ?? "";
    return text == "-" ? "" : text;
  }

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              color == Colors.green ? Icons.check_circle : Icons.error_outline,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Text(
          "Edit Profile",
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 20,
            color: Color(0xFF0E0561),
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: const Color(0xFF0E0561),
        centerTitle: false,
        leading: IconButton(
          icon: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF0E0561).withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.arrow_back, size: 20),
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              const SizedBox(height: 20),

              /// AVATAR SECTION dengan animasi
              Center(
                child: ScaleTransition(
                  scale: _scaleAnimation,
                  child: Stack(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [
                              const Color(0xFF0E0561),
                              const Color(0xFF3225A2),
                            ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0E0561).withOpacity(0.3),
                              blurRadius: 25,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: imageFile != null
                              ? ClipOval(
                                  child: Image.file(
                                    imageFile!,
                                    width: 130,
                                    height: 130,
                                    fit: BoxFit.cover,
                                  ),
                                )
                              : ProfilePhoto(
                                  photoPath: photoPath,
                                  radius: 65,
                                  initial: nameController.text,
                                ),
                        ),
                      ),
                      Positioned(
                        bottom: 5,
                        right: 5,
                        child: GestureDetector(
                          onTap: pickImage,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF0E0561), Color(0xFF3225A2)],
                              ),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.1),
                                  blurRadius: 5,
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.camera_alt,
                              size: 18,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 40),

              /// FORM CARD
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.06),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    /// Header dengan gradient
                    Container(
                      padding: const EdgeInsets.all(15),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF0E0561), Color(0xFF1A0F7A)],
                        ),
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(28),
                          topRight: Radius.circular(28),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(15),
                            ),
                            child: const Icon(
                              Icons.person_outline,
                              size: 22,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 15),
                          const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "Personal Information",
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                "Update your profile details",
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white70,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    /// Content
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          _buildTextField(
                            label: "Full Name",
                            icon: Icons.person_outline,
                            controller: nameController,
                            color: Colors.blue,
                          ),
                          const SizedBox(height: 18),
                          _buildTextField(
                            label: "NIM",
                            icon: Icons.numbers,
                            controller: nimController,
                            color: Colors.purple,
                          ),
                          const SizedBox(height: 18),
                          _buildTextField(
                            label: "Study Program",
                            icon: Icons.school_outlined,
                            controller: prodiController,
                            color: Colors.green,
                          ),
                          const SizedBox(height: 18),
                          _buildTextField(
                            label: "Major",
                            icon: Icons.computer_outlined,
                            controller: majorController,
                            color: Colors.orange,
                          ),
                          const SizedBox(height: 18),
                          _buildTextField(
                            label: "Campus",
                            icon: Icons.location_city,
                            controller: campusController,
                            color: Colors.teal,
                          ),
                          const SizedBox(height: 18),
                          _buildTextField(
                            label: "Email",
                            icon: Icons.email_outlined,
                            controller: emailController,
                            keyboardType: TextInputType.emailAddress,
                            color: Colors.red,
                            readOnly: true,
                          ),
                          const SizedBox(height: 18),

                          /// Gender Dropdown
                          _buildGenderDropdown(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 30),

              /// SAVE BUTTON
              Container(
                width: double.infinity,
                height: 56,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0E0561), Color(0xFF3225A2)],
                  ),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0E0561).withOpacity(0.4),
                      blurRadius: 15,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: ElevatedButton(
                  onPressed: isSaving ? null : saveData,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(isSaving ? Icons.sync : Icons.save, size: 22),
                      const SizedBox(width: 12),
                      Text(
                        isSaving ? "Saving..." : "Save Changes",
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required String label,
    required IconData icon,
    required TextEditingController controller,
    required Color color,
    TextInputType keyboardType = TextInputType.text,
    bool readOnly = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 14, color: color),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: color,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFFF8F9FF),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color.withOpacity(0.2)),
          ),
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            readOnly: readOnly,
            style: const TextStyle(fontSize: 14, color: Color(0xFF1A1A2E)),
            decoration: InputDecoration(
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: color, width: 1.5),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGenderDropdown() {
    final List<String> genderItems = ["Male", "Female"];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.pink.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.person_outline,
                  size: 14,
                  color: Colors.pink,
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                "Gender",
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.pink,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFFF8F9FF),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.pink.withOpacity(0.2)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: DropdownButton<String>(
            value: genderItems.contains(gender) ? gender : "Female",
            isExpanded: true,
            underline: const SizedBox(),
            icon: const Icon(Icons.keyboard_arrow_down, color: Colors.pink),
            dropdownColor: Colors.white,
            items: genderItems.map((e) {
              return DropdownMenuItem(
                value: e,
                child: Row(
                  children: [
                    Icon(
                      e == "Male" ? Icons.male : Icons.female,
                      color: e == "Male" ? Colors.blue : Colors.pink,
                    ),
                    const SizedBox(width: 10),
                    Text(e),
                  ],
                ),
              );
            }).toList(),
            onChanged: (value) {
              setState(() {
                gender = value!;
              });
            },
          ),
        ),
      ],
    );
  }
}
