# Địa Đạo: Iron Earth

Game sinh tồn chiến thuật 3D (Godot 4.7, GDScript): một tổ du kích sống trong mạng địa đạo, đào hầm, giữ bí mật,
đánh trả các đợt càn quét và chiếm lại cứ điểm. Nhân vật, bản đồ và hiệu ứng đều là hư cấu lấy cảm hứng từ lịch sử.

- Thắng: sống sót 15 ngày, hoặc chiếm cả 3 cứ điểm địch.
- Thua: cả tổ hy sinh.
- 4 đặc khu (Củ Chi, Rừng Sác, Vịnh Mốc, Bến Tre), 3 độ khó (Dễ / Thường / Khó).

## Chơi

Cần [Godot 4.7.2](https://godotengine.org/) (bản chuẩn, không cần .NET):

```
godot --path .
```

Hoặc dùng bản đã xuất: xem `doc/release.md`.

| Màn hình cảm ứng | Bàn phím + chuột |
|---|---|
| Cần trái đi, vuốt phải để nhìn | WASD đi; bấm chuột trái vào game để khóa chuột, di chuột để nhìn (Esc nhả) |
| Nút viên đạn bắn | Chuột trái hoặc J / Enter bắn (giữ = liên thanh) |
| Nút Ngắm | Chuột phải |
| Nút Ngồi / Nhặt / Đào / Leo | C / E / F (giữ) / Space (giữ) |
| Đổi vũ khí, Giao việc, Đèn | Q hoặc lăn chuột, R, L |
| Bẫy chông / lựu đạn / mìn | T / Y / N |
| Chạm bản đồ nhỏ | M |

Ván đầu có hướng dẫn ngắn; Cài đặt có đồ họa, nhân vật, súng, âm lượng và độ nhạy chuột.

## Kiểm tra

```
godot --headless --path . tests/test_play.tscn        # và test_combat, test_squad, test_save,
                                                      # test_game_flow, test_survival, test_tutorial
godot --headless --fixed-fps 20 --path . tests/sim_balance.tscn -- 8 cu_chi    # báo cáo cân bằng
godot --headless --path . tests/profile.tscn                                   # chi phí script mỗi khung
```

Tài liệu thiết kế và nhật ký từng tính năng: `doc/dia-dao-3d-plan.md`. Nguồn tài nguyên: `CREDITS.md`.
