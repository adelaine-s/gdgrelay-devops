FROM jenkins/inbound-agent

USER root
                                                                                                                          
RUN apt-get update && apt-get install -y curl git gnupg lsb-release wget docker.io libicu-dev \                                                                               
      && curl -sL https://aka.ms/InstallAzureCLIDeb | bash \                                                                                                                
      && wget -O- https://apt.releases.hashicorp.com/gpg | gpg --dearmor -o /usr/share/keyrings/hashicorp.gpg \                                                             
      && echo "deb [signed-by=/usr/share/keyrings/hashicorp.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" > /etc/apt/sources.list.d/hashicorp.list \     
      && apt-get update \                                                                                                                                                   
      && apt-get install -y terraform \                                                                                                                                     
      && rm -rf /var/lib/apt/lists/*                                                                                                                                        
                                                                                                                                                                                                                                                                                                                                             
RUN curl -sSL https://dot.net/v1/dotnet-install.sh | bash -s -- --channel 8.0 --install-dir /usr/share/dotnet \                                                               
      && ln -s /usr/share/dotnet/dotnet /usr/bin/dotnet

#dotnet ef runs the database migrations
RUN dotnet tool install dotnet-ef --version "8.0.*" --tool-path /usr/local/bin

USER jenkins