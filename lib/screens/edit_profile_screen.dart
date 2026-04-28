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

class _EditProfilePageState extends State<EditProfilePage> with SingleTickerProviderStateMixin {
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
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    )..forward();
    _fadeAnimation = CurvedAnimation(parent: _animationController, curve: Curves.easeOut);
    _scaleAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutBack),
    );

    nameController = TextEditingController(text: widget.data["name"]);
    nimController = TextEditingController(text: widget.data["nim"]);
    prodiController = TextEditingController(text: widget.data["prodi"]);
    majorController = TextEditingController(text: widget.data["major"]);
    campusController = TextEditingController(text: widget.data["campus"]);
    emailController = TextEditingController(text: widget.data["email"]);
    gender = widget.data["gender"] ?? "Female";

    loadImage();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  ///LOAD FOTO DARI STORAGE
  Future<void> loadImage() async {
  final prefs = await SharedPreferences.getInstance();

  final email = prefs.getString("email") ?? "";

  final localPath = prefs.getString("photo_local_$email");
  final url = prefs.getString("photo_url_$email");

  if (localPath != null && localPath.isNotEmpty) {
    setState(() {
      imageFile = File(localPath);
    });
  } else if (url != null && url.isNotEmpty) {
    setState(() {
      photoPath = url;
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
  final prefs = await SharedPreferences.getInstance();

  final email = prefs.getString("email") ?? "";

  //data global (boleh tetap)
  await prefs.setString("name", nameController.text);
  await prefs.setString("email", email);

  //data per akun
  await prefs.setString("nim_$email", nimController.text);
  await prefs.setString("prodi_$email", prodiController.text);
  await prefs.setString("major_$email", majorController.text);
  await prefs.setString("campus_$email", campusController.text);
  await prefs.setString("gender_$email", gender);

  //photo tetap global (karena dari Google / upload)
  final oldPath = prefs.getString("photo");

  if (imageFile != null) {
    final email = prefs.getString("email") ?? "";
    await prefs.setString("photo_local_$email", imageFile!.path);
  } else if (oldPath != null) {
    await prefs.setString("photo", oldPath);
  }

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: const Row(
        children: [
          Icon(Icons.check_circle, color: Colors.white, size: 20),
          SizedBox(width: 10),
          Text("Profile successfully updated"),
        ],
      ),
      backgroundColor: Colors.green,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
  );

  Navigator.pop(context, true);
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
                          child: CircleAvatar(
                            radius: 65,
                            backgroundImage: imageFile != null
                            ? FileImage(imageFile!)
                            : (photoPath != null
                                ? NetworkImage(photoPath!)
                                : const AssetImage('assets/images/profile.jpg') as ImageProvider),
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
                            child: const Icon(Icons.camera_alt, size: 18, color: Colors.white),
                          ),
                        ),
                      )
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
                          colors: [
                            Color(0xFF0E0561),
                            Color(0xFF1A0F7A),
                          ],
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
                  onPressed: saveData,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.save, size: 22),
                      SizedBox(width: 12),
                      Text(
                        "Save Changes",
                        style: TextStyle(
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
            style: const TextStyle(fontSize: 14, color: Color(0xFF1A1A2E)),
            decoration: InputDecoration(
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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
              child: const Icon(Icons.person_outline, size: 14, color: Colors.pink),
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