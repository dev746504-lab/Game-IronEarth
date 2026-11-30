# Mixamo — danh sách tải động tác

1. Vào https://www.mixamo.com, đăng nhập bằng tài khoản Adobe (miễn phí).
2. Giữ nhân vật mặc định **Y Bot** (không cần upload gì).
3. Với **mỗi** động tác dưới đây: gõ tên vào ô tìm kiếm → chọn đúng động tác → nếu có ô **In Place** thì **tích vào** → bấm **Download** với cài đặt:
   - Format: **FBX Binary (.fbx)**
   - Skin: **Without Skin**
   - Frames per Second: **30**
   - Keyframe Reduction: **none**
4. Đặt tên file đúng như cột "Tên file" và lưu tất cả vào thư mục:
   `IronEarth/assets/animations/mixamo/`

Riêng **file đầu tiên (`ybot.fbx`)**: tìm **"T-Pose"**, chọn Skin: **With Skin** (để có khung xương gốc).

| # | Tìm trên Mixamo | In Place | Tên file | Dùng cho |
|---|---|---|---|---|
| 1 | T-Pose | — | `ybot.fbx` (**With Skin**) | khung xương gốc |
| 2 | Idle | — | `idle.fbx` | đứng (không cầm súng) |
| 3 | Walking | ✔ | `walk.fbx` | đi (chế độ chỉ huy) |
| 4 | Rifle Idle | — | `rifle_idle.fbx` | đứng cầm súng |
| 5 | Rifle Walk | ✔ | `rifle_walk.fbx` | đi cầm súng |
| 6 | Rifle Run | ✔ | `rifle_run.fbx` | chạy cầm súng |
| 7 | Crouch Walk (bản cầm súng nếu có: "Rifle Crouch Walk") | ✔ | `crouch_walk.fbx` | đi khom |
| 8 | Crouching Idle (hoặc "Rifle Crouch Idle") | — | `crouch_idle.fbx` | ngồi khom |
| 9 | Rifle Aiming Idle | — | `rifle_aim.fbx` | giương súng ngắm |
| 10 | Firing Rifle | — | `rifle_fire.fbx` | bắn |
| 11 | Toss Grenade | — | `grenade_throw.fbx` | ném lựu đạn |
| 12 | Stabbing (hoặc "Bayonet Stab") | — | `stab.fbx` | đâm giáo |
| 13 | Mining (vung cuốc/cuốc chim) | — | `dig.fbx` | đào hầm |
| 14 | Climbing Ladder | ✔ | `climb.fbx` | leo giếng hầm |
| 15 | Crawling | ✔ | `crawl.fbx` | bò trong hầm |
| 16 | Hit Reaction | — | `hit.fbx` | trúng đạn |
| 17 | Dying | — | `death.fbx` | hy sinh |
| 18 | Climbing To Top | — | `climb_top.fbx` | trèo qua mép giếng/cửa hầm (không có thì game ghép từ động tác leo + khom) |

Thiếu động tác nào (tên trên Mixamo đổi) thì chọn động tác gần nhất, giữ nguyên tên file. Tải xong báo mình — mình sẽ import, ghép vào model người và nối vào game.
