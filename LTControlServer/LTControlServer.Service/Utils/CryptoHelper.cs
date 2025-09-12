using Org.BouncyCastle.Crypto.Parameters;
using Org.BouncyCastle.Crypto;
using Org.BouncyCastle.Security;
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Threading.Tasks;
using Org.BouncyCastle.OpenSsl;

namespace LTControlServer.Service.Utils
{
    public class CryptoHelper
    {
        private string _PirvateKeyString = "-----BEGIN PRIVATE KEY-----\r\nMIIEugIBADANBgkqhkiG9w0BAQEFAASCBKQwggSgAgEAAoIBAQDGKVbv9oa52t8A+Idc8uSV\r\nZ0y+B5SYIynb9H/bIW/gdv6+ZuFl6Qips4oP/hA3mOxJvYHH+uklyr1yJzI+EYeEmaqD1AC+\r\nLOb4aJfeglB7JK1zyO+5F9q9sWL7/fiDYMeY7ZqIWMnNZ/r/wfoPfgk6kfKjOEQ2s+fh+/nR\r\n50UQEyC47QobhUVSsoAKgg5kuHb7JHfx2M9HIOgDCKpEoq2veeYDS1f2F1swYf2mpWQRbAQO\r\nb+hOlEludM+ygyFgVuhlRyDrQWXidu7eamuE7Q3j7Db558wq8PEHLb2DkcsdX7xMcyQOyQDN\r\nblkgrzvt7Mh22MIEczW5fMSY7ZSg7VazAgERAoIBAAPisWQT5IYnbcjNqE0d3FM+QsJ4noV+\r\nLf9LEZDYf68RZF4WGH99CjWGB7oKAFFnZAFyJa6WfQrHvXCrb2qg+J41NYodQUT73F85RDuU\r\nH7IZ0TR3ZBKwJ20hmIdzaUPUuJ6bP0PtqZqdpYyLVTeE+ylOJ+UVLoOVGKAJ9dbwdM4edUWN\r\nmBtVTVlcSn6x6HnlJKS7+RCnrKeR+aUw2ydZ1Ay3rjwhuMR0Lng03plrVjq9BYx4SzFsJZAs\r\ncO12QoZtnAwczDfaYDqBnaJgrwEpaPAYL38H+x4LVcksazv01BPXkES3zjdB1ZTV+BFraODN\r\ngwZm29a7zsb/Qj7pW7j9UpkCgYEA87h+gRcH+VqlwTpqR3iH3xvsEVL5AZZ1DUtA+IJis9Ii\r\nfOERto/6yDCRS9h+s5J9OJiHGmCRGN7Ls3MsPDwVgd6pHabgTzx8NdhMPx/7F9CA2zTEoQOx\r\nqgy4lmNQiLGgG1zvFHUvNEJ3KNBNkdXYHHzbVdFYAS1KhCkYGoJ+q2cCgYEA0CU5O5J+4yqp\r\n55KmdqOKSw3FyE14aE6XHs8MCOtau1S/syeB0kL3UQ1IWT3EgstGsHnx0xV3tNbOnPDHpFxr\r\nUBzhVCPf6v4oUazbTymyDj6Z5XaMJCr9L+abyi57AnfN4z7l+pd8P+RWxNf7xU8jkbN/oGux\r\nAudYDedYNEP3NtUCgYA5WJY8fePCM3JLlUYu7y8HUd0xQLMPbrIhPuIcWuoMMXGGy4uyfDsB\r\n7U9dI+GTqf9YnFwGNNbYrOSisbAOLEFLu+uOgZ4wwvAMq108B4Zf9NMGZsTal3UY8+8ycbiY\r\nokPKM/wE0EdXlysYqXup1/adSo32EyPECqgfGLpglyzdCQKBgFW0+XLh+AMvr19agMdwhD0F\r\nq8ryuRvkIBu+qppCywHXmjq16ilm3k6M/6xGnDXbOzmbn89jMUp2kU+ucFK8pKiEXMhLAdk7\r\negODaVzU7vbOe5q4V9KoSiLIXkQxQbW43E6DT6NrjYO4X/azSY168IdJ6UIOOdQE6AW5nMo6\r\nGn/9AoGADyrkFZ0kzGMZCQsABpWCIGz5kDrz9qhPUgWn3DfhgvlIwk8ualmL0tR4zBdIIHbi\r\nZ3gDsRCtbJhCW7Wmt6ZVjKmWE6Gf5J1NcuXILQ6ttmEaqcYu/bl/va/h1kTDvLFr3z7A973W\r\nLjTFPUWIimVxpu2daTpFFvU/sw10DaUtz80=\r\n-----END PRIVATE KEY-----\r\n";
        /// <summary>
        /// C++代码中GenerateRSAKeyPair生成的公钥私钥
        /// 注意，生成的没有加前面 BEGIN PRIVATE KEY
        /// 这里的解析需要添加下
        /// </summary>
        private string _PubKeyString = "MIIBIDANBgkqhkiG9w0BAQEFAAOCAQ0AMIIBCAKCAQEAxilW7/aGudrfAPiHXPLklWdMvgeU\r\nmCMp2/R/2yFv4Hb+vmbhZekIqbOKD/4QN5jsSb2Bx/rpJcq9cicyPhGHhJmqg9QAvizm+GiX\r\n3oJQeyStc8jvuRfavbFi+/34g2DHmO2aiFjJzWf6/8H6D34JOpHyozhENrPn4fv50edFEBMg\r\nuO0KG4VFUrKACoIOZLh2+yR38djPRyDoAwiqRKKtr3nmA0tX9hdbMGH9pqVkEWwEDm/oTpRJ\r\nbnTPsoMhYFboZUcg60Fl4nbu3mprhO0N4+w2+efMKvDxBy29g5HLHV+8THMkDskAzW5ZIK87\r\n7ezIdtjCBHM1uXzEmO2UoO1WswIBEQ==";
        protected static RSA _PrivateKey { get; private set; } = null;
        public CryptoHelper()
        {
            //加载私钥
            if(_PrivateKey == null)
            {
                _PrivateKey = LoadPkcs8PrivateKey(_PirvateKeyString);
            }
        }

        private bool VerifySignature(string data, string base64Signature)
        {
            return VerifySignature(_PrivateKey,data,base64Signature);
        }

        public string Signature(string data)
        {
            return Signature(_PrivateKey, data);
        }



        // 从PEM格式的私钥字符串加载 RSACryptoServiceProvider
        private RSACryptoServiceProvider LoadPrivateKeyFromPem(string pem)
        {
            PemReader pr = new PemReader(new StringReader(pem));
            var keyPair = pr.ReadObject() as Org.BouncyCastle.Crypto.AsymmetricCipherKeyPair;
            if (keyPair == null)
                throw new ArgumentException("无效的私钥格式");

            RsaPrivateCrtKeyParameters privateKeyParams = (RsaPrivateCrtKeyParameters)keyPair.Private;
            RSAParameters rsaParams = DotNetUtilities.ToRSAParameters(privateKeyParams);

            RSACryptoServiceProvider rsaCsp = new RSACryptoServiceProvider();
            rsaCsp.ImportParameters(rsaParams);

            return rsaCsp;
        }

        // 用私钥对数据签名（SHA256 + PKCS1）
        private string SignData(string data, RSACryptoServiceProvider rsaCsp)
        {
            byte[] dataBytes = Encoding.UTF8.GetBytes(data);

            byte[] signatureBytes = rsaCsp.SignData(dataBytes, CryptoConfig.MapNameToOID("SHA256"));

            return Convert.ToBase64String(signatureBytes);
        }

        // 加载 PEM 格式 RSA 公钥
        private RSA LoadRsaPublicKey(string pem)
        {
            using (var reader = new StringReader(pem))
            {
                var pemReader = new PemReader(reader);
                var keyParams = (RsaKeyParameters)pemReader.ReadObject();
                var rsaParams = DotNetUtilities.ToRSAParameters(keyParams);
                var rsa = new RSACryptoServiceProvider();
                rsa.ImportParameters(rsaParams);
                return rsa;
            }
        }
        private RSA LoadPkcs8PrivateKey(string pem)
        {
            using (var reader = new StringReader(pem))
            {
                var pemReader = new PemReader(reader);
                object obj = pemReader.ReadObject();
                if (obj == null)
                    throw new Exception("无法读取私钥，确保格式正确并包含头尾。");

                if (obj is AsymmetricCipherKeyPair keyPair)
                {
                    var privateKeyParams = (RsaPrivateCrtKeyParameters)keyPair.Private;
                    var rsaParams = DotNetUtilities.ToRSAParameters(privateKeyParams);
                    var rsa = RSA.Create();
                    rsa.ImportParameters(rsaParams);
                    return rsa;
                }
                else if (obj is RsaPrivateCrtKeyParameters privateKeyParams)
                {
                    var rsaParams = DotNetUtilities.ToRSAParameters(privateKeyParams);
                    var rsa = RSA.Create();
                    rsa.ImportParameters(rsaParams);
                    return rsa;
                }
                else if (obj is AsymmetricKeyParameter keyParam)
                {
                    var privateKeyParams2 = keyParam as RsaPrivateCrtKeyParameters;
                    if (privateKeyParams2 != null)
                    {
                        var rsaParams = DotNetUtilities.ToRSAParameters(privateKeyParams2);
                        var rsa = RSA.Create();
                        rsa.ImportParameters(rsaParams);
                        return rsa;
                    }
                }
                else
                {
                    throw new Exception("不支持的私钥类型：" + obj.GetType().FullName);
                }
                throw new Exception("加载私钥失败");
            }
        }
        // 验签
        private bool VerifySignature(RSA rsa, string data, string base64Signature)
        {
            var dataBytes = Encoding.UTF8.GetBytes(data);

            var signature = Convert.FromBase64String(base64Signature);

            return rsa.VerifyData(dataBytes, signature, HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1);
        }

        private string Signature(RSA rsa, string data)
        {
            var dataBytes = Encoding.UTF8.GetBytes(data);



            //var signature = Convert.FromBase64String(base64Signature);

            var vData = rsa.SignData(dataBytes, HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1);
            var signature = Convert.ToBase64String(vData);
            return signature;
        }
    }
}
