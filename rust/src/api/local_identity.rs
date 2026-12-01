use flutter_rust_bridge::frb;
use rcgen::{CertificateParams, DistinguishedName, DnType, KeyPair};

pub struct LocalIdentity {
    pub certificate: String,
    pub private_key: String,
    pub der: Vec<u8>,
}

#[frb(sync)]
pub fn new_local_identity() -> Option<LocalIdentity> {
    let key = KeyPair::generate().ok()?;
    let mut params = CertificateParams::new(vec!["riftborn.local".into()]).ok()?;
    params.distinguished_name = DistinguishedName::new();
    params
        .distinguished_name
        .push(DnType::CommonName, "Riftborn local match");
    let certificate = params.self_signed(&key).ok()?;
    Some(LocalIdentity {
        certificate: certificate.pem(),
        private_key: key.serialize_pem(),
        der: certificate.der().to_vec(),
    })
}
