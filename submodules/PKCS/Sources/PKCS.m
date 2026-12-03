#import <PKCS/PKCS.h>

#include <openssl/x509.h>
#include <openssl/pkcs7.h>
#include <openssl/pem.h>
#ifdef TELEGRAM_USE_BORINGSSL
#include <openssl/bytestring.h>
#endif
#include <openssl/x509v3.h>

@interface MTPKCS ()
- (instancetype)initWithIssuerName:(NSString *)issuerName subjectName:(NSString *)subjectName data:(NSData *)data;
@end

static NSString * _Nullable readName(X509_NAME *subject) {
    if (subject == NULL) {
        return nil;
    }
    BIO *subjectBio = BIO_new(BIO_s_mem());
    if (subjectBio == NULL) {
        return nil;
    }
    if (X509_NAME_print_ex(subjectBio, subject, 0, XN_FLAG_RFC2253) < 0) {
        BIO_free(subjectBio);
        return nil;
    }
    char *dataStart = NULL;
    long nameLength = BIO_get_mem_data(subjectBio, &dataStart);
    NSString *result = [[NSString alloc] initWithBytes:dataStart length:nameLength encoding:NSUTF8StringEncoding];
    BIO_free(subjectBio);
    return result;
}

static NSData * _Nullable readPublicKey(EVP_PKEY *subject) {
    if (subject == NULL) {
        return nil;
    }
    BIO *subjectBio = BIO_new(BIO_s_mem());
    if (subjectBio == NULL) {
        return nil;
    }
    if (PEM_write_bio_PUBKEY(subjectBio, subject) != 1) {
        BIO_free(subjectBio);
        return nil;
    }
    char *dataStart = NULL;
    long nameLength = BIO_get_mem_data(subjectBio, &dataStart);
    NSData *result = [[NSData alloc] initWithBytes:dataStart length:nameLength];
    BIO_free(subjectBio);
    return result;
}

// MARK: NAGRAM — CMS certificates are borrowed until the owning stack is freed.
static MTPKCS * _Nullable parseCertificate(X509 *certificate) {
    NSString *issuer = readName(X509_get_issuer_name(certificate));
    NSString *subject = readName(X509_get_subject_name(certificate));
    EVP_PKEY *publicKey = X509_get_pubkey(certificate);
    NSData *data = readPublicKey(publicKey);
    EVP_PKEY_free(publicKey);
    if (issuer == nil || subject == nil || data == nil) {
        return nil;
    }
    return [[MTPKCS alloc] initWithIssuerName:issuer subjectName:subject data:data];
}

@implementation MTPKCS

- (instancetype)initWithIssuerName:(NSString *)issuerName subjectName:(NSString *)subjectName data:(NSData *)data {
    self = [super init];
    if (self != nil) {
        _issuerName = issuerName;
        _subjectName = subjectName;
        _data = data;
    }
    return self;
}

+ (MTPKCS * _Nullable)parse:(const unsigned char *)buffer size:(int)size {
#if TARGET_OS_IOS
    if (buffer == NULL || size <= 0) {
        return nil;
    }
#ifdef TELEGRAM_USE_BORINGSSL
    // MARK: NAGRAM — Mach-O embeds DER CMS, and BoringSSL requires an allocated output stack.
    STACK_OF(X509) *signers = sk_X509_new_null();
    if (signers == NULL) {
        return nil;
    }
    CBS input;
    CBS_init(&input, buffer, (size_t)size);
    MTPKCS *result = nil;
    if (PKCS7_get_certificates(signers, &input) == 1 && CBS_len(&input) == 0) {
        // Certificate order is unspecified. The signing identity is an end-entity certificate.
        for (size_t index = 0; index < sk_X509_num(signers); index++) {
            X509 *certificate = sk_X509_value(signers, index);
            if (X509_check_ca(certificate) == 0) {
                result = parseCertificate(certificate);
                break;
            }
        }
    }
    sk_X509_pop_free(signers, X509_free);
    return result;
#else
    MTPKCS * _Nullable result = nil;
    PKCS7 *pkcs7 = NULL;
    STACK_OF(X509) *signers = NULL;
    
    pkcs7 = d2i_PKCS7(NULL, &buffer, size);
    if (pkcs7 == NULL) {
        return nil;
    }
    
    if (!PKCS7_type_is_signed(pkcs7)) {
        if (pkcs7) {
            PKCS7_free(pkcs7);
        }
        return nil;
    }
    
    signers = PKCS7_get0_signers(pkcs7, NULL, PKCS7_BINARY);
    if (signers == NULL) {
        if (pkcs7) {
            PKCS7_free(pkcs7);
        }
        return nil;
    }
    
    X509 *cert = sk_X509_value(signers, 0);
    if (cert == NULL) {
        if (signers) {
            sk_X509_free(signers);
        }
        if (pkcs7) {
            PKCS7_free(pkcs7);
        }
        
        return nil;
    }
    
    result = parseCertificate(cert);
    sk_X509_free(signers);
    PKCS7_free(pkcs7);
    return result;
#endif
#else
    return nil;
#endif
   
}

@end
