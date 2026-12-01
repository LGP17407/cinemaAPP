package util;

import java.sql.SQLException;
import java.util.Map;

/**
 * Chuẩn hóa thông báo lỗi từ MySQL (SIGNAL 45000, CHECK 3819, UNIQUE 1062, FK, độ dài...)
 * sang thông điệp tiếng Việt thân thiện cho tầng Service / UI.
 */
public final class SqlExceptionUtil {

    private static final Map<String, String> CHECK_MESSAGES = Map.ofEntries(
            Map.entry("chk_users_full_name", "Họ tên không được để trống."),
            Map.entry("chk_users_email", "Email không hợp lệ."),
            Map.entry("chk_movies_title", "Tên phim không được để trống."),
            Map.entry("chk_movies_duration", "Thời lượng phim phải lớn hơn 0 phút."),
            Map.entry("chk_rooms_name", "Tên phòng chiếu không được để trống."),
            Map.entry("chk_rooms_total_seats", "Tổng số ghế của phòng phải lớn hơn 0."),
            Map.entry("chk_seat_row", "Hàng ghế không được để trống."),
            Map.entry("chk_seat_number", "Số ghế phải lớn hơn 0."),
            Map.entry("chk_showtime_price", "Giá vé cơ bản không được âm."),
            Map.entry("chk_showtime_time", "Giờ kết thúc phải sau giờ bắt đầu."),
            Map.entry("chk_ticket_price", "Giá vé không được âm.")
    );

    private SqlExceptionUtil() {
    }

    public static boolean isDuplicateKey(SQLException e) {
        return e != null && e.getErrorCode() == 1062;
    }

    public static boolean isBusinessRuleError(SQLException e) {
        return e != null && "45000".equals(e.getSQLState());
    }

    public static boolean isValidationFailure(SQLException e) {
        if (e == null) {
            return false;
        }
        int code = e.getErrorCode();
        return isBusinessRuleError(e)
                || code == 3819
                || code == 1062
                || code == 1406
                || code == 1451
                || code == 1452
                || code == 1265
                || code == 1292;
    }

    public static String userMessage(SQLException e) {
        if (e == null) {
            return "Lỗi cơ sở dữ liệu không xác định.";
        }

        String raw = e.getMessage() != null ? e.getMessage() : "";

        if ("45000".equals(e.getSQLState()) && !raw.isBlank()) {
            return raw;
        }

        return switch (e.getErrorCode()) {
            case 3819 -> mapCheckConstraint(raw);
            case 1062 -> mapDuplicateKey(raw);
            case 1406 -> mapDataTooLong(raw);
            case 1451, 1452 -> "Dữ liệu liên quan không tồn tại hoặc đang được sử dụng.";
            case 1265, 1292 -> "Giá trị nhập vào không đúng định dạng hoặc ngoài phạm vi cho phép.";
            default -> raw.isBlank() ? "Lỗi cơ sở dữ liệu." : raw;
        };
    }

    private static String mapCheckConstraint(String raw) {
        for (Map.Entry<String, String> entry : CHECK_MESSAGES.entrySet()) {
            if (raw.contains(entry.getKey())) {
                return entry.getValue();
            }
        }
        return "Dữ liệu không thỏa mãn ràng buộc kiểm tra của cơ sở dữ liệu.";
    }

    private static String mapDuplicateKey(String raw) {
        if (raw.contains("uq_showtime_seat")) {
            return "Có ghế vừa được người khác đặt cho suất chiếu này.";
        }
        if (raw.contains("email")) {
            return "Email này đã được đăng ký.";
        }
        if (raw.contains("room_name")) {
            return "Tên phòng chiếu đã tồn tại.";
        }
        if (raw.contains("uq_room_seat")) {
            return "Vị trí ghế này đã tồn tại trong phòng.";
        }
        return "Dữ liệu bị trùng lặp với bản ghi đã có.";
    }

    private static String mapDataTooLong(String raw) {
        if (raw.contains("'genre'")) {
            return "Thể loại phim tối đa 100 ký tự.";
        }
        if (raw.contains("'title'")) {
            return "Tên phim tối đa 255 ký tự.";
        }
        if (raw.contains("'poster_url'")) {
            return "Poster URL tối đa 500 ký tự.";
        }
        if (raw.contains("'full_name'")) {
            return "Họ tên tối đa 100 ký tự.";
        }
        if (raw.contains("'email'")) {
            return "Email tối đa 150 ký tự.";
        }
        return "Dữ liệu vượt quá độ dài tối đa cho phép.";
    }
}
