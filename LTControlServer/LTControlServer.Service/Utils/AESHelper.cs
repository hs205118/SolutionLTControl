using System;
using System.Collections.Generic;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Utils
{
    public class AESHelper
    {
        protected byte[] _ByteKey {  get; set; } = Encoding.UTF8.GetBytes("sdassdasdwasdf3d");
        protected byte[] _ByteIv = Encoding.UTF8.GetBytes("sdsadaskjh898qwe");
        public AESHelper(byte[] byteKey = null, byte[] byteIv = null)
        {
            if(byteKey != null)
            {
                _ByteKey = byteKey;
            }
            if(byteIv != null)
            {
                _ByteIv = byteIv;
            }
        }

        public string EncryptAES_Base64(string plainText)
        {
            return EncryptAES_Base64(plainText,_ByteKey,_ByteIv);
        }

        public string DecryptAES_Base64(string plainText)
        {
            return DecryptAES_Base64(plainText, _ByteKey, _ByteIv);
        }

        public string EncryptAES_Base64(string plainText, byte[] key, byte[] iv)
        {
            byte[] plainBytes = Encoding.UTF8.GetBytes(plainText);

            using (Aes aes = Aes.Create())
            {
                aes.Mode = CipherMode.CBC;
                aes.Padding = PaddingMode.PKCS7;
                aes.Key = key;
                aes.IV = iv;

                using (ICryptoTransform encryptor = aes.CreateEncryptor())
                {
                    byte[] cipherBytes = encryptor.TransformFinalBlock(plainBytes, 0, plainBytes.Length);
                    return Convert.ToBase64String(cipherBytes); // 无换行的标准 Base64
                }
            }
        }

        public string DecryptAES_Base64(string base64CipherText, byte[] key, byte[] iv)
        {
            byte[] cipherBytes = Convert.FromBase64String(base64CipherText);

            using (Aes aes = Aes.Create())
            {
                aes.Mode = CipherMode.CBC;
                aes.Padding = PaddingMode.PKCS7;
                aes.Key = key;
                aes.IV = iv;

                using (ICryptoTransform decryptor = aes.CreateDecryptor())
                {
                    byte[] plainBytes = decryptor.TransformFinalBlock(cipherBytes, 0, cipherBytes.Length);
                    return Encoding.UTF8.GetString(plainBytes);
                }
            }
        }

        // AES CTR模式变换（用于加密或解密，因对称）
        private byte[] AES_CTR_Transform(byte[] input, byte[] key, byte[] iv)
        {
            using (Aes aes = Aes.Create())
            {
                aes.Mode = CipherMode.ECB; // 用于生成密钥流，不使用 CBC
                aes.Padding = PaddingMode.None;
                aes.Key = key;

                int blockSize = aes.BlockSize / 8; // AES block size in bytes = 16
                byte[] counter = new byte[blockSize];
                Buffer.BlockCopy(iv, 0, counter, 0, Math.Min(iv.Length, blockSize));

                byte[] output = new byte[input.Length];
                int numBlocks = (input.Length + blockSize - 1) / blockSize;

                using (ICryptoTransform encryptor = aes.CreateEncryptor())
                {
                    for (int i = 0; i < numBlocks; i++)
                    {
                        byte[] keystreamBlock = new byte[blockSize];
                        encryptor.TransformBlock(counter, 0, blockSize, keystreamBlock, 0);

                        int blockStart = i * blockSize;
                        int blockLength = Math.Min(blockSize, input.Length - blockStart);

                        for (int j = 0; j < blockLength; j++)
                        {
                            output[blockStart + j] = (byte)(input[blockStart + j] ^ keystreamBlock[j]);
                        }

                        // 递增 counter（小端）
                        for (int k = blockSize - 1; k >= 0; k--)
                        {
                            if (++counter[k] != 0)
                                break;
                        }
                    }
                }
                return output;
            }
        }
    }
}
