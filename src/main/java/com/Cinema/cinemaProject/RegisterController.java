package com.Cinema.cinemaProject;

import java.io.IOException;

import javafx.fxml.FXML;
import javafx.scene.control.Alert;
import javafx.scene.control.Label;
import javafx.scene.control.PasswordField;
import javafx.scene.control.TextField;
import service.UserServices;
import service.UserServices.SignUpResult;

public class RegisterController {

    @FXML private TextField fullNameField;
    @FXML private TextField emailField;
    @FXML private PasswordField passwordField;
    @FXML private PasswordField confirmPasswordField;
    @FXML private Label messageLabel;

    @FXML
    private void handleRegister() {
        String fullName = fullNameField.getText();
        String email = emailField.getText();
        String password = passwordField.getText();
        String confirm = confirmPasswordField.getText();

        // Chỉ kiểm tra xác nhận mật khẩu trên UI; các điều kiện hợp lệ dữ liệu do SQL (sp_register_user + CHECK) xử lý
        if (!password.equals(confirm)) {
            showError("Mật khẩu nhập lại không khớp.");
            confirmPasswordField.clear();
            return;
        }

        SignUpResult result = UserServices.register(fullName, email, password);
        switch (result.status()) {
            case UserServices.SIGNUP_OK -> {
                Alert alert = new Alert(Alert.AlertType.INFORMATION, result.message());
                alert.setHeaderText(null);
                alert.showAndWait();
                goToLogin();
            }
            case UserServices.SIGNUP_EMAIL_EXISTS, UserServices.SIGNUP_VALIDATION_ERROR -> showError(result.message());
            default -> showError(result.message());
        }
    }

    @FXML
    private void goToLogin() {
        try {
            App.setRoot("login");
        } catch (IOException e) {
            showError("Không mở được màn hình đăng nhập.");
            e.printStackTrace();
        }
    }

    private void showError(String message) {
        messageLabel.setText(message);
    }
}
