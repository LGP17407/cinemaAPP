
package service;

import java.sql.CallableStatement;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.Scanner;

import db.DB_CONNECTION;
import model.ModelUser;
import util.SqlExceptionUtil;
import com.Cinema.cinemaProject.Session;

public class UserServices {

    static Scanner sc = new Scanner(System.in);

    public static final String LOGIN_FAILED = "failed";
    public static final String LOGIN_ERROR = "error";

    public static final String SIGNUP_OK = "ok";
    public static final String SIGNUP_EMAIL_EXISTS = "email_exists";
    public static final String SIGNUP_VALIDATION_ERROR = "validation_error";
    public static final String SIGNUP_ERROR = "error";

    public record SignUpResult(String status, String message) {}

    // Đăng ký không đối số (Console) -> gọi Stored Procedure sp_register_user
    public static void signUp() {
        String fullName, email, password, passwordCheck;

        System.out.println("Nhập họ và tên: ");
        fullName = sc.nextLine();

        System.out.println("Nhập email: ");
        email = sc.nextLine();

        System.out.println("Nhập mật khẩu: ");
        password = sc.nextLine();

        System.out.println("Nhập lại mật khẩu: ");
        passwordCheck = sc.nextLine();

        while (!password.equals(passwordCheck)) {
            System.out.println("Mật khẩu nhập lại chưa đúng");
            System.out.println("Mời nhập lại: ");
            passwordCheck = sc.nextLine();
        }

        SignUpResult result = register(fullName, email, password);
        System.out.println(result.message());
    }

    // Đăng ký qua Stored Procedure sp_register_user (trả kèm thông báo từ SQL)
    public static SignUpResult register(String fullName, String email, String password) {
        Connection conn = DB_CONNECTION.getInstance().createConnection();
        if (conn == null) {
            return new SignUpResult(SIGNUP_ERROR, "Không thể kết nối cơ sở dữ liệu.");
        }

        String sql = "{CALL sp_register_user(?, ?, ?)}";

        try (CallableStatement cs = conn.prepareCall(sql)) {
            cs.setString(1, fullName);
            cs.setString(2, email);
            cs.setString(3, password);
            cs.execute();
            return new SignUpResult(SIGNUP_OK, "Đăng ký thành công! Hãy đăng nhập.");
        } catch (SQLException ex) {
            if (SqlExceptionUtil.isDuplicateKey(ex)) {
                return new SignUpResult(SIGNUP_EMAIL_EXISTS, SqlExceptionUtil.userMessage(ex));
            }
            if (SqlExceptionUtil.isValidationFailure(ex)) {
                return new SignUpResult(SIGNUP_VALIDATION_ERROR, SqlExceptionUtil.userMessage(ex));
            }
            System.out.println("SQLException: " + ex.getMessage());
            return new SignUpResult(SIGNUP_ERROR, "Lỗi hệ thống, vui lòng thử lại sau.");
        }
    }

    // Đăng ký có đối số (tương thích ngược)
    public static String signUp(String fullName, String email, String password) {
        return register(fullName, email, password).status();
    }

    // Đăng nhập không đối số (Console)
    public static String signIn() {

        DB_CONNECTION dbConnect = DB_CONNECTION.getInstance();
        Connection conn = dbConnect.createConnection();

        if (conn == null) {
            return LOGIN_ERROR;
        }

        System.out.println("Nhập email: ");
        String email = sc.nextLine();

        System.out.println("Nhập mật khẩu: ");
        String password = sc.nextLine();

        String sql = "SELECT password_hash, role "
                   + "FROM users WHERE email = ?";

        try (PreparedStatement pSt = conn.prepareStatement(sql)) {

            pSt.setString(1, email);

            try (ResultSet rs = pSt.executeQuery()) {

                if (!rs.next()) {
                    return LOGIN_FAILED;
                }

                String storedHash = rs.getString("password_hash");
                String role = rs.getString("role");

                if (PasswordUtil.verify(password, storedHash)) {
                    System.out.println("Đăng nhập thành công");
                    return role;
                }

                return LOGIN_FAILED;
            }

        } catch (SQLException ex) {

            System.out.println("Lỗi CSDL: " + ex.getMessage());
            ex.printStackTrace();

            return LOGIN_ERROR;
        }
    }

    // Đăng nhập có đối số (JavaFX)
    public static String signIn(String email, String password) {

        DB_CONNECTION dbConnect = DB_CONNECTION.getInstance();
        Connection conn = dbConnect.createConnection();

        if (conn == null) {
            return LOGIN_ERROR;
        }

        String sql = "SELECT user_id, password_hash, role "
                   + "FROM users WHERE email = ?";

        try (PreparedStatement pSt = conn.prepareStatement(sql)) {

            pSt.setString(1, email.trim());

            try (ResultSet rs = pSt.executeQuery()) {

                if (!rs.next()) {
                    return LOGIN_FAILED;
                }

                int userId = rs.getInt("user_id");
                String storedHash = rs.getString("password_hash");
                String role = rs.getString("role");

                if (PasswordUtil.verify(password, storedHash)) {

                    Session.login(userId, email, role);

                    System.out.println("Đăng nhập thành công");

                    return role;
                }

                return LOGIN_FAILED;
            }

        } catch (SQLException ex) {

            System.out.println("Lỗi CSDL: " + ex.getMessage());
            ex.printStackTrace();

            return LOGIN_ERROR;
        }
    }

    // Lấy thông tin người dùng theo email
    public static ModelUser getUserByEmail(String email) {

        if (email == null || email.isBlank()) {
            return null;
        }

        DB_CONNECTION dbConnect = DB_CONNECTION.getInstance();
        Connection conn = dbConnect.createConnection();

        if (conn == null) {
            return null;
        }

        String sql = "SELECT user_id, full_name, email, role, "
                   + "DATE_FORMAT(created_at, '%d/%m/%Y') AS created_at "
                   + "FROM users WHERE email = ?";

        try (PreparedStatement pSt = conn.prepareStatement(sql)) {

            pSt.setString(1, email.trim());

            try (ResultSet rs = pSt.executeQuery()) {

                if (rs.next()) {

                    return new ModelUser(
                        rs.getInt("user_id"),
                        rs.getString("full_name"),
                        rs.getString("email"),
                        null,
                        rs.getString("role"),
                        rs.getString("created_at")
                    );
                }
            }

        } catch (SQLException ex) {

            System.out.println("Lỗi CSDL: " + ex.getMessage());
            ex.printStackTrace();
        }

        return null;
    }
}
