package auth

import (
"errors"
"os"
"time"

"github.com/golang-jwt/jwt/v5"
"github.com/google/uuid"
"golang.org/x/crypto/bcrypt"
)

func jwtSecret() []byte {
if s := os.Getenv("JWT_SECRET"); s != "" {
return []byte(s)
}
return []byte("title-quest-dev-secret-change-in-prod")
}

func HashPassword(plain string) (string, error) {
b, err := bcrypt.GenerateFromPassword([]byte(plain), bcrypt.DefaultCost)
return string(b), err
}

func CheckPassword(hash, plain string) bool {
return bcrypt.CompareHashAndPassword([]byte(hash), []byte(plain)) == nil
}

func GenerateToken(userID uuid.UUID, email string) (string, error) {
claims := jwt.MapClaims{
"sub":   userID.String(),
"email": email,
"exp":   time.Now().Add(30 * 24 * time.Hour).Unix(),
"iat":   time.Now().Unix(),
}
token := jwt.NewWithClaims(jwt.SigningMethodHS256, claims)
return token.SignedString(jwtSecret())
}

func ParseToken(tokenStr string) (uuid.UUID, error) {
token, err := jwt.Parse(tokenStr, func(t *jwt.Token) (any, error) {
if _, ok := t.Method.(*jwt.SigningMethodHMAC); !ok {
return nil, errors.New("unexpected signing method")
}
return jwtSecret(), nil
})
if err != nil || !token.Valid {
return uuid.Nil, errors.New("invalid or expired token")
}
claims, ok := token.Claims.(jwt.MapClaims)
if !ok {
return uuid.Nil, errors.New("invalid token claims")
}
sub, _ := claims["sub"].(string)
return uuid.Parse(sub)
}