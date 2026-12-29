def ghostfolio_jwt():
    jwt = nas.succeed("k3s kubectl -n ghostfolio get secret ghostfolio-secrets -o jsonpath='{.data.JWT_SECRET_KEY}'")
    assert jwt, "setup-secrets generated no ghostfolio-secrets"
    return jwt


def check_ghostfolio_jwt(original):
    assert ghostfolio_jwt() == original, "setup-secrets replaced ghostfolio's JWT secret"
