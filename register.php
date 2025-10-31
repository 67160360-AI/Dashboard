<?php
require __DIR__ . '/config_mysqli.php';
require __DIR__ . '/csrf.php'; // เรียกใช้ฟังก์ชัน CSRF ที่มีอยู่

// หมายเหตุ: session_start() และการเชื่อมต่อ $mysqli ถูกจัดการใน config_mysqli.php แล้ว

// --- เตรียมตัวแปรสำหรับฟอร์ม ---
$errors = [];
$success = "";
$email = "";
$display_name = "";

// ฟังก์ชันสำหรับแสดงค่าในฟอร์มอย่างปลอดภัย ป้องกัน XSS
function e($str){ return htmlspecialchars($str ?? "", ENT_QUOTES, "UTF-8"); }

// --- ตรวจสอบเมื่อมีการส่งฟอร์ม (POST) ---
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
  
  // 1. ตรวจสอบ CSRF token โดยใช้ฟังก์ชันจาก csrf.php
  if (!csrf_check($_POST['csrf'] ?? '')) {
    $errors[] = "คำขอไม่ถูกต้อง กรุณารีเฟรชหน้าแล้วลองอีกครั้ง";
  }

  // 2. รับค่าจากฟอร์มและตัดช่องว่าง
  $email        = trim($_POST['email'] ?? "");
  $display_name = trim($_POST['display_name'] ?? "");
  $password     = $_POST['password'] ?? "";

  // 3. ตรวจสอบความถูกต้องของข้อมูล (Validation)
  if (!filter_var($email, FILTER_VALIDATE_EMAIL)) {
    $errors[] = "รูปแบบอีเมลไม่ถูกต้อง";
  }
  if ($display_name === "" || mb_strlen($display_name) > 100) {
    $errors[] = "กรุณากรอกชื่อ-นามสกุล (ไม่เกิน 100 ตัวอักษร)";
  }
  if (strlen($password) < 8) {
    $errors[] = "รหัสผ่านต้องมีความยาวอย่างน้อย 8 ตัวอักษร";
  }

  // 4. ถ้าข้อมูลเบื้องต้นถูกต้อง ให้ตรวจสอบว่าอีเมลซ้ำหรือไม่
  if (!$errors) {
    try {
      $stmt = $mysqli->prepare("SELECT id FROM users WHERE email = ? LIMIT 1");
      $stmt->bind_param("s", $email);
      $stmt->execute();
      $stmt->store_result();
      if ($stmt->num_rows > 0) {
        $errors[] = "อีเมลนี้ถูกใช้งานแล้ว กรุณาใช้อีเมลอื่น";
      }
      $stmt->close();
    } catch (Throwable $e) {
      $errors[] = "เกิดข้อผิดพลาดในการตรวจสอบข้อมูลกับฐานข้อมูล";
    }
  }

  // 5. ถ้าไม่มีข้อผิดพลาดทั้งหมด ให้บันทึกผู้ใช้ใหม่ลงฐานข้อมูล
  if (!$errors) {
    try {
      // เข้ารหัสผ่านก่อนบันทึก
      $password_hash = password_hash($password, PASSWORD_DEFAULT);

      // แก้ไขคำสั่ง INSERT ให้ตรงกับคอลัมน์ในตาราง users (email, display_name, password_hash)
      $stmt = $mysqli->prepare("INSERT INTO users (email, display_name, password_hash) VALUES (?, ?, ?)");
      $stmt->bind_param("sss", $email, $display_name, $password_hash);
      
      if ($stmt->execute()) {
        $success = "สมัครสมาชิกสำเร็จ! คุณสามารถเข้าสู่ระบบได้แล้ว";
        // ล้างค่าในฟอร์มหลังสมัครสำเร็จ
        $email = $display_name = ""; 
      }
      $stmt->close();

    } catch (Throwable $e) {
      // ตรวจจับ error กรณีอีเมลซ้ำ (Duplicate entry)
      if ($mysqli->errno == 1062) {
        $errors[] = "อีเมลนี้ถูกใช้งานแล้ว";
      } else {
        $errors[] = "เกิดข้อผิดพลาดบนเซิร์ฟเวอร์ กรุณาลองใหม่ภายหลัง";
        // หากต้องการดีบัก สามารถ log error จริงได้ เช่น: error_log($e->getMessage());
      }
    }
  }
}
?>
<!doctype html>
<html lang="th">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>สมัครสมาชิก</title>
  <link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
  <style>
    body { min-height: 100vh; display:flex; align-items:center; background-color: #f8f9fa; }
    .register-card { max-width: 450px; width: 100%; }
  </style>
</head>
<body>
  <main class="container d-flex justify-content-center">
    <div class="card shadow-sm register-card p-3 p-md-4">
      <div class="card-body">
        <h1 class="h4 mb-3 text-center">สร้างบัญชีผู้ใช้ใหม่</h1>

        <?php if (!empty($errors)): ?>
          <div class="alert alert-danger py-2">
            <?php foreach ($errors as $m) echo "<div>" . e($m) . "</div>"; ?>
          </div>
        <?php endif; ?>

        <?php if ($success): ?>
          <div class="alert alert-success py-2"><?= e($success) ?></div>
        <?php endif; ?>

        <form method="post" action="register.php" novalidate>
          <input type="hidden" name="csrf" value="<?php echo e(csrf_token()); ?>">
          
          <div class="mb-3">
            <label class="form-label" for="email">อีเมล</label>
            <input class="form-control" type="email" id="email" name="email" value="<?= e($email) ?>" placeholder="you@example.com" required>
          </div>

          <div class="mb-3">
            <label class="form-label" for="display_name">ชื่อ-นามสกุล (ที่ใช้แสดง)</label>
            <input class="form-control" type="text" id="display_name" name="display_name" value="<?= e($display_name) ?>" placeholder="เช่น สมชาย ใจดี" required>
          </div>

          <div class="mb-2">
            <label class="form-label" for="password">รหัสผ่าน</label>
            <input class="form-control" type="password" id="password" name="password" placeholder="••••••••" required>
            <div class="form-text">ต้องมีความยาวอย่างน้อย 8 ตัวอักษร</div>
          </div>
          
          <div class="d-grid mt-4">
            <button class="btn btn-primary" type="submit">สมัครสมาชิก</button>
          </div>
        </form>

        <p class="text-center text-muted mt-3 mb-0 small">
          มีบัญชีอยู่แล้ว? <a href="login.php">เข้าสู่ระบบที่นี่</a>
        </p>
      </div>
    </div>
  </main>
</body>
</html>