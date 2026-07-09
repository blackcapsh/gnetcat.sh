# gnetcat.sh
TCP checking ports like ping, but with graphics (made with AI)


Uso: ./gnetcat.sh -i <IPs> -p <Puertos> [-t <Intervalo>]

Opciones:
  -i  Lista de IPs separadas por comas (Ej: 192.168.1.1,10.0.0.1)
  -p  Lista de puertos separados por comas (Ej: 22,80,443)
  -t  Intervalo de sondeo en segundos (Defecto: 1)

Ejemplos:
  ./gnetcat.sh -i 1.1.1.1 -p 443,80
  ./gnetcat.sh -i 10.0.0.5,10.0.0.6 -p 22
